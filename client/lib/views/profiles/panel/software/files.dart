import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart' show DioException, DioExceptionType;
import 'package:file_picker/file_picker.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/panel_desk.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/views/profiles/panel/software/files_details.dart';
import 'package:fl_clash/views/profiles/panel/software/files_drop.dart';
import 'package:fl_clash/views/profiles/panel/software/files_editor.dart';
import 'package:fl_clash/views/profiles/panel/software/files_entries.dart';
import 'package:fl_clash/views/profiles/panel/software/files_icon.dart';
import 'package:fl_clash/views/profiles/panel/software/files_model.dart';
import 'package:fl_clash/views/profiles/panel/software/files_navigation.dart';
import 'package:fl_clash/views/profiles/panel/software/files_transfers.dart';
import 'package:fl_clash/views/profiles/panel/software/folder_picker.dart';
import 'package:fl_clash/views/profiles/panel/software/widgets.dart';
import 'package:fl_clash/views/profiles/panel/software/window.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' show basename, posix;

/// How many folders back show at once, before the server is asked again.
const _keptFolders = 8;

/// The server's files, laid out as Finder lays out a Mac's.
class PanelFilesView extends ConsumerStatefulWidget {
  const PanelFilesView({
    super.key,
    required this.serverId,
    this.onOpenTerminal,
  });

  final String serverId;
  final ValueChanged<String>? onOpenTerminal;

  @override
  ConsumerState<PanelFilesView> createState() => _PanelFilesViewState();
}

class _PanelFilesViewState extends ConsumerState<PanelFilesView> {
  final _scaffold = GlobalKey<ScaffoldState>();
  final _kept = <String, ProviderSubscription<AsyncValue<PanelFolder>>>{};
  final _offsets = <String, double>{};
  final _history = [PanelFilePlace.home.path];

  /// The paths something is being done to right now.
  final _busy = <String>{};
  var _at = 0;
  String? _selected;
  PanelFileSort _sort = (order: PanelFileOrder.name, descending: false);
  var _grid = false;
  var _hidden = false;
  var _query = '';
  PanelFolder? _arrangedFrom;
  Object? _arrangedBy;
  var _arranged = const <PanelFileEntry>[];

  String get _serverId => widget.serverId;

  String get _path => _history[_at];

  PanelDesk get _desk => ref.read(panelDeskProvider.notifier);

  PanelTransfers get _transfers => ref.read(panelTransfersProvider(_serverId));

  List<PanelFileEntry> get _entries =>
      ref.read(panelFolderProvider(_serverId, _path)).value?.entries ??
      const [];

  String _pathOf(PanelFileEntry entry) => posix.join(_path, entry.name);

  @override
  void initState() {
    super.initState();
    _keep(_path);
  }

  /// One already kept shows what it held last while it loads again.
  void _keep(String path) {
    final provider = panelFolderProvider(_serverId, path);
    final kept = _kept.remove(path);
    if (kept != null) {
      ref.invalidate(provider);
    }
    _kept[path] = kept ?? ref.listenManual(provider, (_, _) {});
    if (_kept.length > _keptFolders) {
      _kept.remove(_kept.keys.first)!.close();
    }
  }

  void _show({String? select}) {
    _scaffold.currentState?.handleExitSearching();
    setState(() {
      _query = '';
      _selected = select;
    });
    _keep(_path);
  }

  void _go(String path, {String? select}) {
    if (path != _path) {
      _history
        ..removeRange(_at + 1, _history.length)
        ..add(path);
      _at++;
    }
    _show(select: select);
  }

  void _step(int by) {
    final at = _at + by;
    if (at < 0 || at >= _history.length) {
      return;
    }
    final left = _path;
    _at = at;
    _show(select: posix.dirname(left) == _path ? posix.basename(left) : null);
  }

  void _up() {
    if (_path != '/') {
      _go(posix.dirname(_path), select: posix.basename(_path));
    }
  }

  void _refresh() => ref.invalidate(panelFolderProvider(_serverId, _path));

  void _sortBy(PanelFileOrder order) => setState(() {
    _sort = (
      order: order,
      descending: _sort.order == order
          ? !_sort.descending
          : order.descendsFirst,
    );
  });

  List<PanelFileEntry> _arrange(PanelFolder folder) {
    final by = (_sort, _hidden, _query);
    if (!identical(folder, _arrangedFrom) || by != _arrangedBy) {
      _arrangedFrom = folder;
      _arrangedBy = by;
      _arranged = arrangePanelFiles(
        folder.entries,
        sort: _sort,
        hidden: _hidden,
        query: _query,
      );
    }
    return _arranged;
  }

  /// Marks [path] as busy while [change] runs, and says whether it went well.
  Future<bool> _run(String path, Future<void> Function() change) async {
    setState(() => _busy.add(path));
    final done = await panelRun(change);
    if (mounted) {
      setState(() => _busy.remove(path));
    }
    return done && mounted;
  }

  void _say(String text) =>
      dialogs.showBanner(text, level: BannerLevel.warning);

  Future<String?> _askName({
    required String title,
    required String value,
    PanelFileEntry? of,
  }) {
    final l = context.appLocalizations;
    final taken = {
      for (final entry in _entries)
        if (entry.name != of?.name) entry.name,
    };
    return showFloatingDialog<String>(
      context: context,
      child: InputDialog(
        title: title,
        value: value,
        selectAll: true,
        validator: (value) =>
            panelFileNameIssue(l, value ?? '', taken: taken.contains),
      ),
    );
  }

  Future<void> _createFolder() async {
    final folder = _path;
    final names = {for (final entry in _entries) entry.name};
    final title = context.appLocalizations.panelFilesNewFolder;
    final name = await _askName(
      title: title,
      value: panelFreeFileName(title, names.contains),
    );
    if (name == null || !mounted) {
      return;
    }
    final path = posix.join(folder, name);
    if (await _run(path, () => _desk.createFolder(_serverId, path)) &&
        folder == _path) {
      setState(() => _selected = name);
    }
  }

  Future<void> _rename(PanelFileEntry entry) async {
    if (_refusesSystem(entry)) {
      return;
    }
    final folder = _path;
    final path = _pathOf(entry);
    final name = await _askName(
      title: context.appLocalizations.fingerprintRename,
      value: entry.name,
      of: entry,
    );
    if (name == null || name == entry.name || !mounted) {
      return;
    }
    if (await _run(
          path,
          () => _desk.moveFile(_serverId, path, posix.join(folder, name)),
        ) &&
        folder == _path) {
      setState(() => _selected = name);
    }
  }

  Future<void> _move(PanelFileEntry entry) async {
    if (_refusesSystem(entry)) {
      return;
    }
    final path = _pathOf(entry);
    final folder = await showPanelFolderPicker(
      context,
      serverId: _serverId,
      start: _path,
    );
    if (folder == null || folder == posix.dirname(path) || !mounted) {
      return;
    }
    if (folder == path || posix.isWithin(path, folder)) {
      _say(currentAppLocalizations.panelFilesMoveInside);
      return;
    }
    await _run(path, () async {
      try {
        await _desk.moveFile(_serverId, path, posix.join(folder, entry.name));
      } on DioException catch (error) {
        if (error.type != DioExceptionType.receiveTimeout &&
            error.error is! TimeoutException) {
          rethrow;
        }
        _say(currentAppLocalizations.panelFilesMoveSlow);
      }
    });
  }

  Future<void> _delete(PanelFileEntry entry) async {
    if (_refusesSystem(entry)) {
      return;
    }
    final l = context.appLocalizations;
    final path = _pathOf(entry);
    if (_busy.contains(path)) {
      return;
    }
    PanelFolder? inside;
    if (entry.kind == 'dir' &&
        !await _run(path, () async {
          final api = await ref.read(panelApiProvider(_serverId).future);
          inside = await api.folder(path);
        })) {
      return;
    }
    final confirmed = await dialogs.showMessage(
      title: l.panelFilesDeleteTitle(entry.shownName),
      message: TextSpan(
        text: switch (inside) {
          null =>
            entry.isLink ? l.panelFilesDeleteLink : l.panelFilesDeleteFile,
          PanelFolder(entries: []) => l.panelFilesDeleteEmpty,
          PanelFolder(:final entries, truncated: true) =>
            l.panelFilesDeleteFolderMany(entries.length),
          PanelFolder(:final entries) => l.panelFilesDeleteFolder(
            entries.length,
          ),
        },
      ),
      confirmText: l.delete,
      destructive: true,
    );
    if (confirmed != true || !mounted) {
      return;
    }
    await _run(
      path,
      () => _desk.deleteFile(
        _serverId,
        path,
        recursive: inside?.entries.isNotEmpty ?? false,
      ),
    );
  }

  bool _refusesSystem(PanelFileEntry entry) {
    if (!isPanelSystemPath(_pathOf(entry))) {
      return false;
    }
    _say(context.appLocalizations.panelFilesSystemItem);
    return true;
  }

  Future<void> _open(PanelFileEntry entry) async {
    final path = _pathOf(entry);
    if (_busy.contains(path)) {
      return;
    }
    final l = context.appLocalizations;
    if (entry.isFolder) {
      _go(path);
      return;
    }
    if (entry.kind == 'other') {
      _say(l.panelFilesSpecialItem);
      return;
    }
    if (!PanelFileType.of(entry).mayBeText) {
      await _offerDownload(entry, l.panelFilesCannotOpen);
      return;
    }
    if (entry.kind == 'file' && entry.size > panelMaxTextBytes) {
      await _offerDownload(entry, l.panelFilesTooLargeToOpen);
      return;
    }
    PanelTextFile? file;
    var isText = true;
    if (!await _run(path, () async {
      final api = await ref.read(panelApiProvider(_serverId).future);
      try {
        file = await api.textFile(path);
      } on PanelException catch (error) {
        if (!error.conflictsOn('state')) {
          rethrow;
        }
        isText = false;
      }
    })) {
      return;
    }
    if (!isText) {
      await _offerDownload(entry, l.panelFilesCannotOpen);
      return;
    }
    if (mounted && file != null && posix.dirname(path) == _path) {
      await BaseNavigator.push(
        context,
        PanelFileEditor(serverId: _serverId, path: path, file: file!),
      );
    }
  }

  Future<void> _offerDownload(PanelFileEntry entry, String message) async {
    final path = _pathOf(entry);
    final wanted = await dialogs.showMessage(
      title: entry.shownName,
      message: TextSpan(text: message),
      confirmText: currentAppLocalizations.panelFilesDownload,
    );
    if (wanted == true && mounted) {
      _download(entry, path);
    }
  }

  void _download(PanelFileEntry entry, String path) {
    if (!system.isDesktop && entry.size > panelPhoneDownloadBytes) {
      _say(currentAppLocalizations.panelFilesPhoneTooLarge);
      return;
    }
    _transfers.download(path);
  }

  bool _takesDrop(String? into) {
    final folder = into == null ? _path : posix.join(_path, into);
    final overview = panelOverviewProvider(_serverId);
    return PanelInWindow.isFrontOf(context) &&
        !(ref.exists(overview) && ref.read(overview).hasError) &&
        ref.read(panelFolderProvider(_serverId, _path)).hasValue &&
        !isPanelKernelPath(folder) &&
        !_busy.contains(folder);
  }

  Future<void> _receive(String? into, List<String> paths) async {
    final folder = into == null ? _path : posix.join(_path, into);
    final (:files, :issues) = await sortPanelDrop(paths);
    if (!mounted) {
      return;
    }
    if (issues.isNotEmpty) {
      _say(PanelDropIssue.note(currentAppLocalizations, issues));
    }
    if (files.isEmpty) {
      return;
    }
    var inside = into == null
        ? ref.read(panelFolderProvider(_serverId, folder)).value
        : null;
    if (inside == null &&
        !await _run(folder, () async {
          final api = await ref.read(panelApiProvider(_serverId).future);
          inside = await api.folder(folder);
        })) {
      return;
    }
    await _send(folder, inside!.entries, [
      for (final file in files) (file: file, name: basename(file.path)),
    ]);
  }

  Future<void> _upload() async {
    final folder = _path;
    final picked = <({File file, String name})>[];
    await panelRun(() async {
      for (final file in await FilePicker.pickFiles()) {
        if (file.path case final path?) {
          picked.add((file: File(path), name: file.name));
        }
      }
    });
    if (picked.isEmpty || !mounted) {
      return;
    }
    await _send(
      folder,
      ref.read(panelFolderProvider(_serverId, folder)).value?.entries ??
          const [],
      picked,
    );
  }

  /// Uploads [picked] to [folder], asking first about names [entries] has.
  Future<void> _send(
    String folder,
    List<PanelFileEntry> entries,
    List<({File file, String name})> picked,
  ) async {
    final here = {for (final entry in entries) entry.name: entry};
    final given = <String>{};
    bool taken(String name) =>
        here.containsKey(name) ||
        given.contains(name) ||
        _transfers.isArriving(posix.join(folder, name));
    bool replaceable(String name) =>
        taken(name) && !(here[name]?.isFolder ?? false);
    final clashes = [
      for (final (file: _, :name) in picked)
        if (taken(name)) name,
    ];
    var replaces = false;
    if (clashes.isNotEmpty) {
      final l = context.appLocalizations;
      final choice = await dialogs.showChoices<bool>(
        title: l.panelFilesUpload,
        message: TextSpan(
          text: clashes.length == 1
              ? l.panelFilesUploadTaken(panelShownFileName(clashes.single))
              : l.panelFilesUploadTakenMany(clashes.length),
        ),
        choices: [
          (false, l.panelFilesKeepBoth),
          if (clashes.any(replaceable)) (true, l.replace),
        ],
      );
      if (choice == null || !mounted) {
        return;
      }
      replaces = choice;
    }
    for (final (:file, :name) in picked) {
      final overwrite = replaces && replaceable(name) && given.add(name);
      final to = overwrite ? name : panelFreeFileName(name, taken);
      given.add(to);
      _transfers.upload(file, posix.join(folder, to), overwrite: overwrite);
    }
  }

  void _openTerminal() {
    final path = _path;
    openPanelTerminal(
      context,
      serverId: _serverId,
      title: context.appLocalizations.panelTerminal,
      command: panelShownFileName(path) == path
          ? "cd -- '${path.replaceAll("'", r"'\''")}'; "
                r'exec "${SHELL:-/bin/sh}"'
          : '',
      onOpenTerminal: widget.onOpenTerminal,
    );
  }

  List<PopupMenuItem> _menuOf(PanelFileEntry entry) {
    final l = context.appLocalizations;
    final path = _pathOf(entry);
    return [
      if (entry.kind != 'other')
        PopupMenuItem(
          glyph: AppGlyphs.openExternal,
          label: l.panelAppOpen,
          onPressed: () => unawaited(_open(entry)),
        ),
      if (entry.kind != 'other' && !entry.isFolder)
        PopupMenuItem(
          glyph: AppGlyphs.cloudDownload,
          label: l.panelFilesDownload,
          onPressed: () => _download(entry, path),
        ),
      PopupMenuItem(
        glyph: AppGlyphs.edit,
        label: l.fingerprintRename,
        onPressed: () => unawaited(_rename(entry)),
      ),
      PopupMenuItem(
        glyph: AppGlyphs.folder,
        label: l.panelFilesMoveTo,
        onPressed: () => unawaited(_move(entry)),
      ),
      PopupMenuItem(
        glyph: AppGlyphs.copy,
        label: l.panelFilesCopyPath,
        onPressed: () => dialogs.copy(path),
      ),
      PopupMenuItem(
        glyph: AppGlyphs.info,
        label: l.panelFilesDetails,
        onPressed: () => unawaited(
          showPanelFileDetails(
            context,
            serverId: _serverId,
            path: path,
            entry: entry,
          ),
        ),
      ),
      PopupMenuItem(
        glyph: AppGlyphs.delete,
        label: l.delete,
        danger: true,
        section: const PopupMenuSection(),
        onPressed: () => unawaited(_delete(entry)),
      ),
    ];
  }

  PopupMenuItem _newFolderItem({required bool enabled}) => PopupMenuItem(
    glyph: AppGlyphs.folderAdd,
    label: context.appLocalizations.panelFilesNewFolder,
    onPressed: enabled ? () => unawaited(_createFolder()) : null,
  );

  List<PopupMenuItem> _pageMenu({
    required bool narrow,
    required bool writable,
  }) {
    final l = context.appLocalizations;
    return [
      if (narrow) _newFolderItem(enabled: writable),
      if (narrow)
        PopupMenuItem(
          glyph: _grid ? AppGlyphs.appsList : AppGlyphs.dashboard,
          label: _grid ? l.list : l.icon,
          onPressed: () => setState(() => _grid = !_grid),
        ),
      PopupMenuItem(
        glyph: AppGlyphs.sort,
        label: l.sort,
        subItems: [
          for (final order in PanelFileOrder.values)
            PopupMenuItem(
              label: order.label(l),
              checked: order == _sort.order,
              onPressed: () => _sortBy(order),
            ),
        ],
      ),
      PopupMenuItem(
        glyph: AppGlyphs.eye,
        label: l.panelFilesShowHidden,
        checked: _hidden,
        onPressed: () => setState(() => _hidden = !_hidden),
      ),
      PopupMenuItem(
        glyph: AppGlyphs.refresh,
        label: l.refresh,
        section: const PopupMenuSection(),
        onPressed: _refresh,
      ),
      PopupMenuItem(
        glyph: AppGlyphs.terminal,
        label: l.panelOpenInTerminal,
        onPressed: _openTerminal,
      ),
    ];
  }

  Widget _buildEmpty(PanelFolder folder, {required bool writable}) {
    final l = context.appLocalizations;
    if (_query.trim().isNotEmpty) {
      return PanelEmptyState(glyph: AppGlyphs.search, title: l.noSearchResults);
    }
    if (folder.entries.isNotEmpty) {
      return PanelEmptyState(
        glyph: AppGlyphs.eyeOff,
        title: l.panelFilesOnlyHidden,
        action: TonalButton(
          size: TonalButtonSize.bar,
          glyph: AppGlyphs.eye,
          label: l.panelFilesShowHidden,
          onPressed: () => setState(() => _hidden = true),
        ),
      );
    }
    return PanelEmptyState(
      picture: const PanelFileIcon(type: PanelFileType.folder, size: 76),
      title: l.panelFilesEmpty,
      action: writable
          ? TonalButton(
              size: TonalButtonSize.bar,
              glyph: AppGlyphs.upload,
              label: l.panelFilesUpload,
              onPressed: () => unawaited(_upload()),
            )
          : null,
    );
  }

  Widget _buildFolder(
    PanelFolder folder, {
    required bool narrow,
    required bool writable,
    required String? dropInto,
  }) {
    final l = context.appLocalizations;
    final path = _path;
    final entries = _arrange(folder);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!writable)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: PanelNotice(
              tone: PanelTone.neutral,
              title: l.panelFilesReadOnly,
            ),
          ),
        if (!narrow && !_grid && entries.isNotEmpty)
          PanelFileHeader(sort: _sort, onSort: _sortBy),
        Expanded(
          child: ContextMenuRegion(
            menuBuilder: (_) => [
              _newFolderItem(enabled: writable),
              PopupMenuItem(
                glyph: AppGlyphs.upload,
                label: l.panelFilesUpload,
                onPressed: writable ? () => unawaited(_upload()) : null,
              ),
              PopupMenuItem(
                glyph: AppGlyphs.refresh,
                label: l.refresh,
                section: const PopupMenuSection(),
                onPressed: _refresh,
              ),
            ],
            child: entries.isEmpty
                ? Center(
                    child: SingleChildScrollView(
                      child: _buildEmpty(folder, writable: writable),
                    ),
                  )
                : PanelFileEntries(
                    key: ValueKey((path, _grid)),
                    entries: entries,
                    selected: _selected,
                    dropInto: dropInto,
                    isBusy: (entry) => _busy.contains(_pathOf(entry)),
                    grid: _grid,
                    compact: narrow,
                    offset: _offsets[path] ?? 0,
                    onScrolled: (offset) => _offsets[path] = offset,
                    onSelect: (entry) {
                      if (entry.name != _selected) {
                        setState(() => _selected = entry.name);
                      }
                    },
                    onOpen: (entry) => unawaited(_open(entry)),
                    onRename: (entry) => unawaited(_rename(entry)),
                    onDelete: (entry) => unawaited(_delete(entry)),
                    menuOf: _menuOf,
                    footer: folder.truncated && _query.isEmpty
                        ? l.panelFilesTooMany(folder.entries.length)
                        : null,
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildContent(
    AsyncValue<PanelFolder> folder, {
    required bool narrow,
    required bool writable,
  }) {
    final error = folder.error;
    if (error is PanelException &&
        error.status == HttpStatus.notFound &&
        !error.isOutdated &&
        !folder.isLoading) {
      final l = context.appLocalizations;
      return Center(
        child: SingleChildScrollView(
          child: PanelEmptyState(
            glyph: AppGlyphs.folder,
            title: l.panelFilesGone,
            action: TonalButton(
              size: TonalButtonSize.bar,
              glyph: AppGlyphs.arrowUp,
              label: l.panelSiteFolderUp,
              onPressed: _up,
            ),
          ),
        ),
      );
    }
    return PanelSoftwareContent(
      serverId: _serverId,
      value: folder,
      onRetry: _refresh,
      builder: (folder) => PanelFileDropArea(
        takes: _takesDrop,
        onDrop: (into, paths) => unawaited(_receive(into, paths)),
        builder: (_, spot) => _buildFolder(
          folder,
          narrow: narrow,
          writable: writable,
          dropInto: spot?.into,
        ),
      ),
    );
  }

  Map<ShortcutActivator, VoidCallback> get _shortcuts {
    final mac = system.isMacOS;
    return {
      SingleActivator(LogicalKeyboardKey.arrowUp, meta: mac, alt: !mac): _up,
      if (mac) ...{
        const SingleActivator(LogicalKeyboardKey.bracketLeft, meta: true): () =>
            _step(-1),
        const SingleActivator(
          LogicalKeyboardKey.bracketRight,
          meta: true,
        ): () =>
            _step(1),
      } else ...{
        const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true): () =>
            _step(-1),
        const SingleActivator(LogicalKeyboardKey.arrowRight, alt: true): () =>
            _step(1),
      },
    };
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final path = _path;
    final folder = ref.watch(panelFolderProvider(_serverId, path));
    final writable = !isPanelKernelPath(path);
    final canChange = writable && folder.hasValue;
    final page = WidthBuilder(
      builder: (context, width) {
        final narrow = width < panelNarrowWidth;
        final margin = narrow ? 8.0 : context.listInsets.margin;
        return Scaffold(
          key: _scaffold,
          backgroundColor: SkyColors.of(context).clear,
          title:
              PanelFilePlace.at(path)?.label(l) ??
              panelShownFileName(posix.basename(path)),
          searchInBar: true,
          searchState: AppBarSearchState(
            onSearch: (query) {
              if (query != _query) {
                setState(() => _query = query);
              }
            },
          ),
          iconActions: [
            IconButtonData(
              glyph: AppGlyphs.upload,
              tooltip: l.panelFilesUpload,
              onPressed: canChange ? () => unawaited(_upload()) : null,
            ),
          ],
          menuItems: _pageMenu(narrow: narrow, writable: canChange),
          header: PanelFilePathBar(
            path: path,
            narrow: narrow,
            grid: _grid,
            onBack: _at > 0 ? () => _step(-1) : null,
            onForward: _at < _history.length - 1 ? () => _step(1) : null,
            onUp: path == '/' ? null : _up,
            onGo: _go,
            onGrid: (grid) => setState(() => _grid = grid),
            onNewFolder: canChange ? () => unawaited(_createFolder()) : null,
          ),
          body: Padding(
            padding: EdgeInsets.symmetric(horizontal: margin),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                if (!narrow) PanelFileSidebar(path: path, onGo: _go),
                Expanded(
                  child: Column(
                    children: [
                      Expanded(
                        child: _buildContent(
                          folder,
                          narrow: narrow,
                          writable: writable,
                        ),
                      ),
                      Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: context.listInsets.margin - margin,
                        ),
                        child: PanelTransferBar(serverId: _serverId),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    return PopGuard(
      // A window closes with the button of its own.
      onPop: _at > 0 && !PanelInWindow.of(context)
          ? (_) {
              _step(-1);
              return false;
            }
          : null,
      child: PanelBackdrop(
        child: CallbackShortcuts(bindings: _shortcuts, child: page),
      ),
    );
  }
}

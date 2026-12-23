import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/panel_desk.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/views/profiles/panel/software/files_model.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

/// What a phone can hand to its own "save as", which takes a file whole.
const panelPhoneDownloadBytes = 100 << 20;

const _atOnce = 2;
const _progressStep = Duration(milliseconds: 80);
const _doneLinger = Duration(seconds: 4);
const _rowHeight = 56.0;
const _shownRows = 3;

/// The transfers of a server go on when its window is closed, and a window
/// opened later finds them.
final panelTransfersProvider = Provider.family<PanelTransfers, String>((
  ref,
  serverId,
) {
  // Taking the server off the list calls off what still goes to it.
  ref.watch(panelServerProvider(serverId).select((server) => server == null));
  final transfers = PanelTransfers._(ref, serverId);
  ref.onDispose(transfers.dispose);
  return transfers;
});

enum PanelTransferState { waiting, running, done, failed }

class PanelTransfer {
  PanelTransfer._({
    required this.path,
    required this.isUpload,
    required this.run,
  });

  /// Where it is, or is to go, on the server.
  final String path;
  final bool isUpload;

  /// Answers where on this device a download went, null when the user backed
  /// out of saving it.
  final Future<String?> Function(PanelTransfer transfer) run;

  var state = PanelTransferState.waiting;
  var done = 0;
  var total = -1;
  Object? error;
  String savedTo = '';
  var _cancel = PanelTransferCancel();

  String get name => p.posix.basename(path);

  bool get isPending =>
      state == PanelTransferState.waiting ||
      state == PanelTransferState.running;
}

class PanelTransfers extends ChangeNotifier {
  PanelTransfers._(this._ref, this._serverId);

  final Ref _ref;
  final String _serverId;
  final _items = <PanelTransfer>[];
  final _lingering = <Timer>{};
  Timer? _progress;
  var _disposed = false;

  List<PanelTransfer> get items => UnmodifiableListView(_items);

  /// Whether an upload is on its way to [path], which no list shows yet.
  bool isArriving(String path) => _items.any(
    (item) => item.isUpload && item.isPending && item.path == path,
  );

  void upload(File source, String path, {bool overwrite = false}) => _add(
    PanelTransfer._(
      path: path,
      isUpload: true,
      run: (transfer) async {
        await _ref
            .read(panelDeskProvider.notifier)
            .uploadFile(
              _serverId,
              source,
              path,
              overwrite: overwrite,
              onProgress: _reporterOf(transfer),
              cancel: transfer._cancel,
            );
        return '';
      },
    ),
  );

  void download(String path) => _add(
    PanelTransfer._(
      path: path,
      isUpload: false,
      run: savesThroughDialog ? _toSaveDialog : _toDownloads,
    ),
  );

  Future<void> _fetch(
    PanelTransfer transfer,
    File target, {
    PanelTransferProgress? onProgress,
  }) => _ref
      .read(panelDeskProvider.notifier)
      .downloadFile(
        _serverId,
        transfer.path,
        target,
        onProgress: onProgress ?? _reporterOf(transfer),
        cancel: transfer._cancel,
      );

  Future<String?> _toDownloads(PanelTransfer transfer) async {
    final folder =
        (await _downloadsFolder())?.path ?? await FilePicker.getDirectoryPath();
    if (folder == null) {
      return null;
    }
    // Named only once it is all here: another program may take the name in the
    // meantime, and a long one would leave no room for the mark of a part.
    final held = File(p.join(folder, 'myntra-${transfer.hashCode}'));
    await _fetch(transfer, held);
    try {
      final name = panelFreeFileName(
        panelLocalFileName(transfer.name),
        (name) =>
            FileSystemEntity.typeSync(
              p.join(folder, name),
              followLinks: false,
            ) !=
            FileSystemEntityType.notFound,
      );
      return held.renameSync(p.join(folder, name)).path;
    } on FileSystemException {
      await held.safeDelete();
      throw const PanelLocalFileException(PanelLocalFileIssue.write);
    }
  }

  @visibleForTesting
  static Future<Directory?> Function() downloadsDirectory =
      getDownloadsDirectory;

  static Future<Directory?> _downloadsFolder() async {
    try {
      final folder = await downloadsDirectory();
      return folder != null && await folder.exists() ? folder : null;
    } on Exception {
      return null;
    }
  }

  @visibleForTesting
  static bool savesThroughDialog = !system.isDesktop;

  Future<String?> _toSaveDialog(PanelTransfer transfer) async {
    final held = await appPath.tempFilePath;
    final report = _reporterOf(transfer);
    await _fetch(
      transfer,
      File(held),
      onProgress: (done, total) {
        // A link does not tell the size of what it leads to.
        if (math.max(done, total) > panelPhoneDownloadBytes) {
          throw MessageException(
            currentAppLocalizations.panelFilesPhoneTooLarge,
          );
        }
        report(done, total);
      },
    );
    final saved = await picker.saveFileWithPath(
      panelLocalFileName(transfer.name),
      held,
    );
    return saved == null ? null : '';
  }

  void cancel(PanelTransfer transfer) {
    transfer._cancel.cancel();
    _remove(transfer);
  }

  void retry(PanelTransfer transfer) {
    transfer
      ..state = PanelTransferState.waiting
      ..error = null
      ..done = 0
      .._cancel = PanelTransferCancel();
    _changed();
    _next();
  }

  PanelTransferProgress _reporterOf(PanelTransfer transfer) => (done, total) {
    transfer
      ..done = done
      ..total = total;
    _progress ??= Timer(_progressStep, () {
      _progress = null;
      _changed();
    });
  };

  void _add(PanelTransfer transfer) {
    _items.add(transfer);
    _changed();
    _next();
  }

  void _remove(PanelTransfer transfer) {
    if (_items.remove(transfer)) {
      _changed();
      _next();
    }
  }

  void _changed() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  void _next() {
    if (_disposed) {
      return;
    }
    var free =
        _atOnce -
        _items.where((item) => item.state == PanelTransferState.running).length;
    for (final transfer in _items.toList()) {
      if (free > 0 && transfer.state == PanelTransferState.waiting) {
        free--;
        unawaited(_run(transfer));
      }
    }
  }

  Future<void> _run(PanelTransfer transfer) async {
    final cancel = transfer._cancel;
    transfer.state = PanelTransferState.running;
    _changed();
    try {
      final savedTo = await transfer.run(transfer);
      if (cancel.isCancelled || savedTo == null) {
        _remove(transfer);
        return;
      }
      transfer
        ..savedTo = savedTo
        ..state = PanelTransferState.done;
      if (transfer.isUpload) {
        late final Timer timer;
        timer = Timer(_doneLinger, () {
          _lingering.remove(timer);
          _remove(transfer);
        });
        _lingering.add(timer);
      }
    } on Object catch (error) {
      if (cancel.isCancelled) {
        _remove(transfer);
        return;
      }
      if (error is! Exception) {
        rethrow;
      }
      transfer
        ..error = error
        ..state = PanelTransferState.failed;
    }
    _changed();
    _next();
  }

  @override
  void dispose() {
    _disposed = true;
    _progress?.cancel();
    for (final timer in _lingering) {
      timer.cancel();
    }
    for (final transfer in _items) {
      transfer._cancel.cancel();
    }
    super.dispose();
  }
}

/// The transfers of [serverId] at the foot of its files, gone with the last.
class PanelTransferBar extends ConsumerWidget {
  const PanelTransferBar({super.key, required this.serverId});

  final String serverId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final transfers = ref.watch(panelTransfersProvider(serverId));
    return ListenableBuilder(
      listenable: transfers,
      builder: (context, _) {
        final items = transfers.items;
        if (items.isEmpty) {
          return const SizedBox.shrink();
        }
        final height = _rowHeight.ap(context);
        return Padding(
          padding: EdgeInsets.only(top: 8, bottom: 12 + context.bottomInset),
          child: SizedBox(
            height: height * items.length.clamp(1, _shownRows),
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: context.raisedSurfaceLevel.colorOf(context.colorScheme),
                shape: AppShape.lg,
              ),
              child: PrismListView(
                itemExtent: height,
                itemCount: items.length,
                itemBuilder: (_, index) => _TransferRow(
                  key: ObjectKey(items[index]),
                  transfer: items[index],
                  onClose: () => transfers.cancel(items[index]),
                  onRetry: () => transfers.retry(items[index]),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _TransferRow extends StatelessWidget {
  const _TransferRow({
    super.key,
    required this.transfer,
    required this.onClose,
    required this.onRetry,
  });

  final PanelTransfer transfer;
  final VoidCallback onClose;
  final VoidCallback onRetry;

  Future<void> _showInFolder() =>
      panelRun(() => launchUrl(Uri.directory(p.dirname(transfer.savedTo))));

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final PanelTransfer(:state, :done, :total, :isUpload, :error) = transfer;
    final running = state == PanelTransferState.running;
    final failed = state == PanelTransferState.failed;
    final small = AppTextStyle.caption1
        .of(context)
        .copyWith(
          color: failed ? colorScheme.error : colorScheme.onSurfaceVariant,
          fontFeatures: const [FontFeature.tabularFigures()],
        );
    final note = switch (state) {
      PanelTransferState.waiting => l.panelFilesWaiting,
      PanelTransferState.running =>
        total > 0
            ? '${done.traffic.show} / ${total.traffic.show}'
            : done.traffic.show,
      PanelTransferState.done =>
        isUpload ? l.panelFilesUploaded : l.panelFilesDownloaded,
      PanelTransferState.failed => panelErrorMessage(error!),
    };
    final name = Text(
      panelShownFileName(transfer.name),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppTextStyle.footnote
          .of(context)
          .copyWith(color: colorScheme.onSurface),
    );
    return Padding(
      padding: const EdgeInsets.only(left: 14, right: 6),
      child: Row(
        children: [
          switch (state) {
            PanelTransferState.done => GlyphIcon(
              AppGlyphs.checkCircle,
              fill: 1,
              size: 20,
              color: colorScheme.success,
            ),
            PanelTransferState.failed => GlyphIcon(
              AppGlyphs.error,
              fill: 1,
              size: 20,
              color: colorScheme.error,
            ),
            _ => GlyphIcon(
              isUpload ? AppGlyphs.upload : AppGlyphs.cloudDownload,
              size: 20,
              color: colorScheme.primary,
            ),
          },
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: running ? 6 : 1,
              children: [
                if (running)
                  Row(
                    spacing: 12,
                    children: [
                      Expanded(child: name),
                      Text(note, style: small),
                    ],
                  )
                else ...[
                  name,
                  HoverTooltip(
                    message: failed ? note : '',
                    child: Text(
                      note,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: small,
                    ),
                  ),
                ],
                if (running)
                  RepaintBoundary(
                    child: LinearProgressIndicator(
                      value: total > 0 ? done / total : null,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          if (failed)
            IconButton(
              tooltip: l.retry,
              onPressed: onRetry,
              icon: const GlyphIcon(AppGlyphs.refresh, size: 20),
            ),
          if (transfer.savedTo.isNotEmpty)
            IconButton(
              tooltip: l.panelFilesShowInFolder,
              onPressed: _showInFolder,
              icon: const GlyphIcon(AppGlyphs.folder, size: 20),
            ),
          IconButton(
            tooltip: transfer.isPending ? l.cancel : l.close,
            onPressed: onClose,
            icon: const GlyphIcon(AppGlyphs.close, size: 18),
          ),
        ],
      ),
    );
  }
}

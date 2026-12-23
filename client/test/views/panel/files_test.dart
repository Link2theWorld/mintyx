import 'dart:async';
import 'dart:io';

import 'package:code_forge/code_forge.dart';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/pages/editor.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/panel_desk.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/software/files.dart';
import 'package:fl_clash/views/profiles/panel/software/files_editor.dart';
import 'package:fl_clash/views/profiles/panel/software/files_entries.dart';
import 'package:fl_clash/views/profiles/panel/software/files_icon.dart';
import 'package:fl_clash/views/profiles/panel/software/files_model.dart';
import 'package:fl_clash/views/profiles/panel/software/files_transfers.dart';
import 'package:fl_clash/views/profiles/panel_server.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../helpers/app_paths.dart';
import '../../helpers/fake_panel.dart';
import '../../helpers/glyph_finders.dart';
import '../../plugins/code_forge/support.dart' show initEditorNative;
import 'ops_harness.dart';

const _phone = Size(375, 812);

class _Picks extends FilePickerPlatform {
  _Picks(this.files);

  final List<File> files;

  @override
  Future<List<PlatformFile>> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async => [for (final file in files) _Pick(file)];
}

final class _Pick extends PlatformFile {
  _Pick(this.file);

  final File file;

  @override
  String get name => p.basename(file.path);

  @override
  Uri get uri => file.uri;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

PanelFileEntry _file(
  String name, {
  int size = 10,
  int day = 1,
  String kind = 'file',
  String mode = '0644',
}) => PanelFileEntry(
  name: name,
  kind: kind,
  size: size,
  mode: mode,
  owner: 'root',
  modifiedAt: DateTime.utc(2026, 12, day, 12),
);

void main() {
  late FakePanels panels;
  late Directory local;

  setUpAll(initEditorNative);

  setUp(() async {
    panels = FakePanels();
    local = await Directory.systemTemp.createTemp('panel_files');
    addTearDown(() => local.delete(recursive: true));
    final downloads = PanelTransfers.downloadsDirectory;
    PanelTransfers.downloadsDirectory = () async => local;
    addTearDown(() => PanelTransfers.downloadsDirectory = downloads);
  });

  Widget view({ValueChanged<String>? onOpenTerminal}) =>
      PanelFilesView(serverId: 'tokyo', onOpenTerminal: onOpenTerminal);

  List<String> shown(WidgetTester tester) => [
    for (final entry
        in tester
            .widget<PanelFileEntries>(find.byType(PanelFileEntries))
            .entries)
      entry.name,
  ];

  void pick(List<File> files) {
    final before = FilePickerPlatform.instance;
    FilePickerPlatform.instance = _Picks(files);
    addTearDown(() => FilePickerPlatform.instance = before);
  }

  File made(String name, [String text = 'x']) =>
      File(p.join(local.path, name))..writeAsStringSync(text);

  Finder entry(String name) => find.descendant(
    of: find.byType(PanelFileEntries),
    matching: find.text(name),
  );

  Future<void> click(
    WidgetTester tester,
    Finder at, {
    int buttons = kPrimaryButton,
  }) async {
    final gesture = await tester.startGesture(
      tester.getCenter(at),
      kind: PointerDeviceKind.mouse,
      buttons: buttons,
    );
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 20));
  }

  Future<void> doubleClick(WidgetTester tester, Finder at) async {
    await click(tester, at);
    await click(tester, at);
    await tester.pumpAndSettle();
  }

  Future<void> settleFiles(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> menu(
    WidgetTester tester,
    String name,
    String item, {
    bool settle = true,
  }) async {
    await click(tester, entry(name), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(PopupMenu), matching: find.text(item)),
    );
    settle ? await tester.pumpAndSettle() : await settleFiles(tester);
  }

  group('getting around', () {
    testWidgets('a click picks, two open, and the bar leads back, forward '
        'and up', (tester) async {
      await pumpOpsPage(tester, panels, view());
      expect(find.text('Home'), findsWidgets);
      await click(tester, entry('照片备份'));
      await tester.pumpAndSettle();
      expect(shown(tester), contains('照片备份'));
      await click(tester, entry('照片备份'));
      await tester.pumpAndSettle();
      expect(shown(tester), ['旅行视频.mp4', '春节.jpg', '全家福.jpg']..sort());
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(shown(tester), contains('待办事项.txt'));
      await tester.tap(find.byTooltip('Forward'));
      await tester.pumpAndSettle();
      expect(shown(tester), contains('春节.jpg'));
      await tester.tap(find.byTooltip('Up one level'));
      await tester.pumpAndSettle();
      expect(shown(tester), contains('待办事项.txt'));
    });

    testWidgets('the sidebar and each step of the path lead there', (
      tester,
    ) async {
      await pumpOpsPage(tester, panels, view());
      await tester.tap(find.text('Websites'));
      await tester.pumpAndSettle();
      expect(shown(tester), ['使用说明']);
      await tester.tap(find.text('var'));
      await tester.pumpAndSettle();
      expect(shown(tester), ['www']);
      await tester.tap(find.text('Whole disk'));
      await tester.pumpAndSettle();
      expect(shown(tester), containsAll(['etc', 'root', 'bin']));
    });

    testWidgets('a folder that is not there says so and leads up', (
      tester,
    ) async {
      await pumpOpsPage(tester, panels, view());
      await tester.tap(find.text('Logs'));
      await tester.pumpAndSettle();
      expect(find.text('This folder does not exist'), findsOneWidget);
      await tester.tap(find.widgetWithText(TonalButton, 'Up one level'));
      await tester.pumpAndSettle();
      expect(shown(tester), ['www']);
    });

    testWidgets('a phone opens with one tap and its back button goes to the '
        'folder before', (tester) async {
      await pumpOpsPage(tester, panels, view(), size: _phone);
      await tester.tap(entry('照片备份'));
      await tester.pumpAndSettle();
      expect(shown(tester), contains('春节.jpg'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(shown(tester), contains('待办事项.txt'));
      await tester.longPress(entry('backup.sh'));
      await tester.pumpAndSettle();
      expect(find.text('Copy path'), findsOneWidget);
    });

    testWidgets('keys walk the list and open what they stop at', (
      tester,
    ) async {
      await pumpOpsPage(tester, panels, view());
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      final entries = tester.widget<PanelFileEntries>(
        find.byType(PanelFileEntries),
      );
      expect(entries.selected, entries.entries[1].name);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(shown(tester), contains('春节.jpg'));
    });

    testWidgets('a terminal opens in the folder on show', (tester) async {
      final commands = <String>[];
      await pumpOpsPage(tester, panels, view(onOpenTerminal: commands.add));
      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open in terminal'));
      await tester.pumpAndSettle();
      expect(commands.single, startsWith("cd -- '/root'; "));
    });
  });

  group('looking', () {
    testWidgets('columns sort, and once more the other way', (tester) async {
      panels.folders['/root'] = [
        _file('b 10.txt', size: 5, day: 3),
        _file('b 2.txt', size: 900, day: 1),
        _file('a.txt', size: 30, day: 2),
        _file('zoo', kind: 'dir', day: 1),
      ];
      await pumpOpsPage(tester, panels, view());
      expect(shown(tester), ['zoo', 'a.txt', 'b 2.txt', 'b 10.txt']);
      await tester.tap(find.text('Size'));
      await tester.pumpAndSettle();
      expect(shown(tester), ['zoo', 'b 2.txt', 'a.txt', 'b 10.txt']);
      await tester.tap(find.text('Changed'));
      await tester.pumpAndSettle();
      expect(shown(tester), ['zoo', 'b 10.txt', 'a.txt', 'b 2.txt']);
      await tester.tap(find.text('Changed'));
      await tester.pumpAndSettle();
      expect(shown(tester), ['zoo', 'b 2.txt', 'a.txt', 'b 10.txt']);
    });

    testWidgets('picking one does not sort them all again', (tester) async {
      List<PanelFileEntry> entries() => tester
          .widget<PanelFileEntries>(find.byType(PanelFileEntries))
          .entries;
      await pumpOpsPage(tester, panels, view());
      final before = entries();
      await click(tester, entry('backup.sh'));
      await tester.pumpAndSettle();
      expect(entries(), same(before));
    });

    testWidgets('hidden files come out when asked for', (tester) async {
      panels.folders['/root'] = [_file('.bashrc')];
      await pumpOpsPage(tester, panels, view());
      expect(find.text('Only hidden files here'), findsOneWidget);
      await tester.tap(find.text('Show hidden files'));
      await tester.pumpAndSettle();
      expect(shown(tester), ['.bashrc']);
    });

    testWidgets('search narrows the folder and ends on leaving it', (
      tester,
    ) async {
      await pumpOpsPage(tester, panels, view());
      await tester.tap(find.byTooltip('Search'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText), '备份');
      await tester.pumpAndSettle();
      expect(shown(tester), ['照片备份']);
      await tester.enterText(find.byType(EditableText), 'nothing like it');
      await tester.pumpAndSettle();
      expect(find.text('No matching results'), findsOneWidget);
      await tester.tap(find.text('Websites'));
      await tester.pumpAndSettle();
      expect(shown(tester), ['使用说明']);
    });

    testWidgets('icons take the place of the rows', (tester) async {
      await pumpOpsPage(tester, panels, view());
      await tester.tap(findLabeled('Icon'));
      await tester.pumpAndSettle();
      expect(find.text('Changed'), findsNothing);
      expect(entry('backup.sh'), findsOneWidget);
      await doubleClick(tester, entry('照片备份'));
      expect(shown(tester), contains('春节.jpg'));
    });

    testWidgets('five thousand files build only the rows in view, and the '
        'last says there are more', (tester) async {
      panels.folders['/root'] = [
        for (var i = 0; i < 5000; i++) _file('$i.log'),
      ];
      await pumpOpsPage(
        tester,
        panels,
        view(),
        overrides: [
          panelFolderProvider('tokyo', '/root').overrideWith(
            (_) async => PanelFolder(
              path: '/root',
              entries: panels.folders['/root']!,
              truncated: true,
            ),
          ),
        ],
      );
      expect(find.byType(PanelFileIcon).evaluate().length, lessThan(60));
      final scroll = tester.state<ScrollableState>(
        find.descendant(
          of: find.byType(PanelFileEntries),
          matching: find.byType(Scrollable),
        ),
      );
      scroll.position.jumpTo(scroll.position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(find.textContaining('only the first 5000'), findsOneWidget);
    });

    testWidgets('a byte that is no letter shows as one, and the path keeps '
        'it', (tester) async {
      panels.folders['/root'] = [_file('坏\uEF80名', kind: 'dir')];
      panels.folders['/root/坏\uEF80名'] = [_file('里面.txt')];
      await pumpOpsPage(tester, panels, view());
      await doubleClick(tester, entry('坏\uFFFD名'));
      expect(shown(tester), ['里面.txt']);
      expect(panels.requests, contains('Tokyo folder /root/坏\uEF80名'));
    });

    testWidgets('info says in words who may look and change', (tester) async {
      panels.folders['/root'] = [_file('secret', mode: '0640')];
      await pumpOpsPage(tester, panels, view());
      await menu(tester, 'secret', 'Info');
      expect(find.text('The owner and the group'), findsOneWidget);
      expect(find.text('Only the owner'), findsOneWidget);
      expect(find.text('/root'), findsOneWidget);
    });

    testWidgets('the running system\'s own folders are only for looking', (
      tester,
    ) async {
      panels.folders['/'] = [_file('proc', kind: 'dir')];
      panels.folders['/proc'] = [_file('cpuinfo')];
      await pumpOpsPage(tester, panels, view());
      await tester.tap(find.text('Whole disk'));
      await tester.pumpAndSettle();
      await doubleClick(tester, entry('proc'));
      expect(find.textContaining('only be looked at'), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(
              find.widgetWithGlyph(IconButton, AppGlyphs.upload),
            )
            .onPressed,
        isNull,
      );
    });
  });

  group('changing', () {
    testWidgets('a new folder shows picked', (tester) async {
      await pumpOpsPage(tester, panels, view());
      await tester.tap(find.byTooltip('New folder'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText), 'a/b');
      await tester.pumpAndSettle();
      expect(find.text('A name cannot contain “/”'), findsOneWidget);
      await tester.enterText(find.byType(EditableText), '下载');
      await tester.pumpAndSettle();
      expect(find.textContaining('already a file or folder'), findsOneWidget);
      await tester.enterText(find.byType(EditableText), '合同');
      await tester.pumpAndSettle();
      await tapDialogButton(tester, 'Submit');
      final entries = tester.widget<PanelFileEntries>(
        find.byType(PanelFileEntries),
      );
      expect(entries.selected, '合同');
      expect(shown(tester), contains('合同'));
    });

    testWidgets('renaming moves it beside itself', (tester) async {
      await pumpOpsPage(tester, panels, view());
      await menu(tester, 'backup.sh', 'Rename');
      await tester.enterText(find.byType(EditableText), '备份.sh');
      await tester.pumpAndSettle();
      await tapDialogButton(tester, 'Submit');
      expect(shown(tester), contains('备份.sh'));
      expect(panels.bodies['moveFile /root/backup.sh'], {'to': '/root/备份.sh'});
    });

    testWidgets('moving asks where, and a slow one is not an error', (
      tester,
    ) async {
      await pumpOpsPage(tester, panels, view());
      panels.answersLost['moveFile'] = DioException.receiveTimeout(
        timeout: const Duration(minutes: 30),
        requestOptions: RequestOptions(),
      );
      await menu(tester, 'backup.sh', 'Move to…');
      await tester.tap(find.text('下载').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Use this folder'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('still at it'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(panels.bodies['moveFile /root/backup.sh'], {
        'to': '/root/下载/backup.sh',
      });
      expect(shown(tester), isNot(contains('backup.sh')));
    });

    testWidgets('deleting a folder first counts what goes with it', (
      tester,
    ) async {
      await pumpOpsPage(tester, panels, view());
      await menu(tester, '照片备份', 'Delete');
      expect(find.text('Delete “照片备份”?'), findsOneWidget);
      expect(find.textContaining('3 items inside'), findsOneWidget);
      await tapDialogButton(tester, 'Cancel');
      expect(shown(tester), contains('照片备份'));
      await menu(tester, '照片备份', 'Delete');
      await tapDialogButton(tester, 'Delete');
      expect(shown(tester), isNot(contains('照片备份')));
      expect(
        panels.requests,
        contains('Tokyo deleteFile /root/照片备份 recursive'),
      );
    });

    testWidgets('a slow move over SSH, which times out by another name, is no '
        'error either', (tester) async {
      await pumpOpsPage(tester, panels, view());
      panels.answersLost['moveFile'] = DioException(
        requestOptions: RequestOptions(),
        error: TimeoutException(null),
      );
      await menu(tester, 'backup.sh', 'Move to…');
      await tester.tap(find.text('下载').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Use this folder'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('still at it'), findsOneWidget);
      await tester.pumpAndSettle();
    });

    testWidgets('a held delete key asks once', (tester) async {
      await pumpOpsPage(tester, panels, view());
      await click(tester, entry('照片备份'));
      final gate = panels.gates['Tokyo folder /root/照片备份'] = Completer<void>();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.delete);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.delete);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.delete);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.delete);
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.text('Delete “照片备份”?'), findsOneWidget);
      await tapDialogButton(tester, 'Cancel');
      expect(find.text('Delete “照片备份”?'), findsNothing);
      expect(
        panels.requests.where((call) => call == 'Tokyo folder /root/照片备份'),
        hasLength(1),
      );
    });

    testWidgets('what the server cannot do without stays', (tester) async {
      await pumpOpsPage(tester, panels, view());
      await tester.tap(find.text('Whole disk'));
      await tester.pumpAndSettle();
      await menu(tester, 'etc', 'Delete');
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('cannot do without it'), findsOneWidget);
      expect(panels.requests.where((call) => call.contains('delete')), isEmpty);
      await tester.pumpAndSettle();
    });
  });

  group('transfers', () {
    testWidgets('an upload shows up in the folder and tells it is done', (
      tester,
    ) async {
      pick([made('新照片.jpg', 'pixels')]);
      await pumpOpsPage(tester, panels, view());
      await tester.tap(find.byTooltip('Upload'));
      await settleFiles(tester);
      expect(shown(tester), contains('新照片.jpg'));
      expect(find.text('Uploaded'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('Uploaded'), findsNothing);
    });

    testWidgets('a taken name is kept, replaced or called off', (tester) async {
      pick([made('backup.sh', 'mine'), made('下载', 'a file')]);
      await pumpOpsPage(tester, panels, view());
      await tester.tap(find.byTooltip('Upload'));
      await tester.pumpAndSettle();
      expect(find.textContaining('2 of these names'), findsOneWidget);
      await tapDialogButton(tester, 'Cancel');
      expect(panels.uploads, isEmpty);

      await tester.tap(find.byTooltip('Upload'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Replace'));
      await settleFiles(tester);
      expect(panels.uploads.keys, {'/root/backup.sh', '/root/下载 2'});

      panels.uploads.clear();
      pick([made('backup.sh', 'mine')]);
      await tester.tap(find.byTooltip('Upload'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Rename and upload'));
      await settleFiles(tester);
      expect(panels.uploads.keys, {'/root/backup 2.sh'});
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });

    testWidgets('an upload under way can be called off, and one that failed '
        'says why and goes again', (tester) async {
      pick([made('旅行.mp4')]);
      const request = 'Tokyo upload /root/旅行.mp4';
      panels.gates[request] = Completer<void>();
      await pumpOpsPage(tester, panels, view());
      await tester.tap(find.byTooltip('Upload'));
      await settleFiles(tester);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(PanelTransferBar),
          matching: find.byTooltip('Cancel'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(LinearProgressIndicator), findsNothing);

      panels
        ..gates.clear()
        ..callFailures['upload'] = const PanelException(
          status: 403,
          code: 'forbidden',
          field: 'denied',
        );
      await tester.tap(find.byTooltip('Upload'));
      await settleFiles(tester);
      expect(find.textContaining('the disk is read-only'), findsOneWidget);
      await tester.tap(find.byTooltip('Retry'));
      await settleFiles(tester);
      expect(panels.uploads.keys, {'/root/旅行.mp4'});
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });

    testWidgets('a download lands in Downloads beside one of its name', (
      tester,
    ) async {
      made('backup.sh', 'older');
      await pumpOpsPage(tester, panels, view());
      await menu(tester, 'backup.sh', 'Download', settle: false);
      expect(find.text('Downloaded'), findsOneWidget);
      expect(find.byTooltip('Open its folder'), findsOneWidget);
      expect(
        File(p.join(local.path, 'backup 2.sh')).readAsStringSync(),
        contains('restic'),
      );
      expect(File(p.join(local.path, 'backup.sh')).readAsStringSync(), 'older');
    });

    testWidgets('a download steps aside for what another program saved under '
        'its name meanwhile', (tester) async {
      final gate = panels.gates['Tokyo download /root/backup.sh'] =
          Completer<void>();
      await pumpOpsPage(tester, panels, view());
      await menu(tester, 'backup.sh', 'Download', settle: false);
      made('backup.sh', 'theirs');
      gate.complete();
      await settleFiles(tester);
      expect(
        {
          for (final file in local.listSync().cast<File>())
            p.basename(file.path): file.readAsStringSync(),
        },
        {'backup.sh': 'theirs', 'backup 2.sh': contains('restic')},
      );
    });

    testWidgets('a name as long as names get comes down too', (tester) async {
      final name = 'a' * 255;
      panels.folders['/root'] = [_file(name)];
      final container = await pumpOpsPage(tester, panels, view());
      container.read(panelTransfersProvider('tokyo')).download('/root/$name');
      await settleFiles(tester);
      expect(find.text('Downloaded'), findsOneWidget);
      expect(p.basename(local.listSync().single.path), name);
    });

    testWidgets('a phone is not made to hold a huge file behind a link', (
      tester,
    ) async {
      await useAppPaths(local);
      PanelTransfers.savesThroughDialog = true;
      addTearDown(() => PanelTransfers.savesThroughDialog = false);
      panels.sizes['/root/backup.sh'] = 2 << 30;
      await pumpOpsPage(tester, panels, view());
      await menu(tester, 'backup.sh', 'Download', settle: false);
      expect(find.textContaining('too large for a phone'), findsOneWidget);
      expect(local.listSync(), isEmpty);
    });

    testWidgets('a transfer of a server that was removed is called off', (
      tester,
    ) async {
      final gate = panels.gates['Tokyo download /root/backup.sh'] =
          Completer<void>();
      final container = await pumpOpsPage(tester, panels, view());
      await tester.pumpWidget(const SizedBox());
      final transfers = container.read(panelTransfersProvider('tokyo'))
        ..download('/root/backup.sh')
        ..download('/root/backup.sh')
        ..download('/root/backup.sh');
      await settleFiles(tester);
      await tester.runAsync(
        () => container.read(panelServersProvider.notifier).remove('tokyo'),
      );
      expect(container.read(panelTransfersProvider('tokyo')).items, isEmpty);
      gate.complete();
      await settleFiles(tester);
      expect(transfers.items, hasLength(1));
      expect(
        panels.requests.where((call) => call.startsWith('Tokyo download')),
        hasLength(2),
      );
    });

    testWidgets('a transfer outlives its page', (tester) async {
      pick([made('旅行.mp4')]);
      final gate = panels.gates['Tokyo upload /root/旅行.mp4'] =
          Completer<void>();
      final container = await pumpOpsPage(tester, panels, view());
      await tester.tap(find.byTooltip('Upload'));
      await settleFiles(tester);
      await tester.pumpWidget(const SizedBox());
      gate.complete();
      await settleFiles(tester);
      expect(panels.uploads.keys, {'/root/旅行.mp4'});
      expect(
        container.read(panelTransfersProvider('tokyo')).items.single.state,
        PanelTransferState.done,
      );
      await tester.pump(const Duration(seconds: 5));
    });
  });

  group('text', () {
    Future<CodeForgeController> open(WidgetTester tester, String name) async {
      await click(tester, entry(name));
      await click(tester, entry(name));
      await settleFiles(tester);
      await settleFiles(tester);
      return tester.state<EditorViewState>(find.byType(EditorView)).controller!;
    }

    Finder save() => find.widgetWithGlyph(IconButton, AppGlyphs.check);

    testWidgets('an edit is marked, saves and is marked no more', (
      tester,
    ) async {
      await pumpOpsPage(tester, panels, view());
      final controller = await open(tester, '待办事项.txt');
      expect(findLabeled('Not saved yet'), findsNothing);
      controller.replaceRange(0, 0, '0. 先备份\n');
      await settleFiles(tester);
      expect(findLabeled('Not saved yet'), findsOneWidget);
      await tester.tap(save());
      await settleFiles(tester);
      expect(panels.texts['/root/待办事项.txt'], startsWith('0. 先备份\n1. '));
      expect(findLabeled('Not saved yet'), findsNothing);
      controller.replaceRange(0, 0, '!');
      await settleFiles(tester);
      expect(findLabeled('Not saved yet'), findsOneWidget);
      await tester.tap(save());
      await settleFiles(tester);
      expect(panels.texts['/root/待办事项.txt'], startsWith('!0. '));
    });

    testWidgets('one changed elsewhere is loaded anew or written over', (
      tester,
    ) async {
      const path = '/root/待办事项.txt';
      await pumpOpsPage(tester, panels, view());
      final controller = await open(tester, '待办事项.txt');
      controller.replaceRange(0, 0, '我的\n');
      panels.texts[path] = '别人的\n';
      await settleFiles(tester);
      await tester.tap(save());
      await settleFiles(tester);
      expect(find.textContaining('changed elsewhere'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Keep mine'));
      await settleFiles(tester);
      expect(panels.texts[path], startsWith('我的\n'));

      controller.replaceRange(0, 0, '又改\n');
      panels.texts[path] = '别人的\n';
      await settleFiles(tester);
      await tester.tap(save());
      await settleFiles(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Load the new one'));
      await settleFiles(tester);
      expect(controller.text, '别人的\n');
      expect(findLabeled('Not saved yet'), findsNothing);
      expect(panels.texts[path], '别人的\n');
    });

    testWidgets('a file from Windows keeps its line ends', (tester) async {
      panels.texts['/root/backup.sh'] = 'one\r\ntwo\r\n';
      await pumpOpsPage(tester, panels, view());
      final controller = await open(tester, 'backup.sh');
      controller.replaceRange(0, 0, 'zero\n');
      await settleFiles(tester);
      await tester.tap(save());
      await settleFiles(tester);
      expect(panels.texts['/root/backup.sh'], 'zero\r\none\r\ntwo\r\n');
    });

    testWidgets('one stray Windows line does not turn a whole script into '
        'Windows lines', (tester) async {
      panels.texts['/root/backup.sh'] = '#!/bin/sh\necho 1\r\necho 2\n';
      await pumpOpsPage(tester, panels, view());
      final controller = await open(tester, 'backup.sh');
      controller.replaceRange(controller.length, controller.length, 'echo 3\n');
      await settleFiles(tester);
      await tester.tap(save());
      await settleFiles(tester);
      expect(
        panels.texts['/root/backup.sh'],
        '#!/bin/sh\necho 1\necho 2\necho 3\n',
      );
    });

    testWidgets('a script or an old copy opens whatever its name says', (
      tester,
    ) async {
      panels.folders['/root'] = [
        _file('apt-compat', mode: '0755'),
        _file('sshd_config.bak'),
      ];
      panels
        ..texts['/root/apt-compat'] = '#!/bin/sh\n'
        ..texts['/root/sshd_config.bak'] = 'Port 22\n';
      await pumpOpsPage(tester, panels, view());
      expect((await open(tester, 'apt-compat')).text, '#!/bin/sh\n');
      await tester.binding.handlePopRoute();
      await settleFiles(tester);
      expect((await open(tester, 'sshd_config.bak')).text, 'Port 22\n');
    });

    testWidgets('leaving with an edit asks first', (tester) async {
      await pumpOpsPage(tester, panels, view());
      final controller = await open(tester, 'backup.sh');
      controller.replaceRange(0, 0, '# ');
      await settleFiles(tester);
      await tester.binding.handlePopRoute();
      await settleFiles(tester);
      expect(find.text('Save the changes?'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Save'));
      await settleFiles(tester);
      expect(find.byType(PanelFileEditor), findsNothing);
      expect(panels.texts['/root/backup.sh'], startsWith('# #!/bin/sh'));
    });

    testWidgets('what is no text, or too much of it, is offered as a '
        'download', (tester) async {
      panels.folders['/root'] = [
        _file('照片.jpg'),
        _file('大日志.log', size: panelMaxTextBytes + 1),
        _file('神秘'),
      ];
      await pumpOpsPage(tester, panels, view());
      await doubleClick(tester, entry('照片.jpg'));
      expect(find.textContaining('does not open here'), findsOneWidget);
      await tapDialogButton(tester, 'Cancel');
      await doubleClick(tester, entry('大日志.log'));
      expect(find.textContaining('too large to open'), findsOneWidget);
      await tapDialogButton(tester, 'Cancel');
      await doubleClick(tester, entry('神秘'));
      expect(find.textContaining('does not open here'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Download'));
      await settleFiles(tester);
      expect(File(p.join(local.path, '神秘')).existsSync(), isTrue);
    });

    testWidgets('a window with an edit in it asks before it closes', (
      tester,
    ) async {
      await pumpOpsPage(
        tester,
        panels,
        PanelServerView(serverId: 'tokyo'),
        size: const Size(1360, 860),
      );
      await openPanelApp(tester, 'Files');
      final controller = await open(tester, 'backup.sh');
      controller.replaceRange(0, 0, '# ');
      await settleFiles(tester);
      await tester.tap(
        find
            .descendant(of: frontPanelWindow, matching: findLabeled('Close'))
            .first,
      );
      await settleFiles(tester);
      expect(find.text('Save the changes?'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await settleFiles(tester);
      expect(find.byType(PanelFilesView, skipOffstage: false), findsOneWidget);
    });
  });

  test('names tell what a file is', () {
    PanelFileType of(String name, {String mode = '0644'}) =>
        PanelFileType.of(_file(name, mode: mode));
    expect(of('照片.JPG'), PanelFileType.image);
    expect(of('site.tar.gz'), PanelFileType.archive);
    expect(of('.bashrc'), PanelFileType.other);
    expect(of('xray', mode: '0755'), PanelFileType.program);
    expect(of('README'), PanelFileType.other);
    expect(
      PanelFileType.of(
        const PanelFileEntry(
          name: 'www',
          kind: 'link',
          target: '/var/www',
          targetKind: 'dir',
        ),
      ),
      PanelFileType.folder,
    );
  });

  test('the folders a server cannot lose are told from the rest', () {
    for (final path in ['/', '/etc', '/usr/bin', '/lib64', '/proc/1']) {
      expect(isPanelSystemPath(path), isTrue, reason: path);
    }
    for (final path in ['/root/a', '/etc/nginx', '/library/a', '/procs']) {
      expect(isPanelSystemPath(path), isFalse, reason: path);
    }
    expect(isPanelKernelPath('/run/x'), isTrue);
    expect(isPanelKernelPath('/etc'), isFalse);
  });

  test('a name made for this device leaves out what its disk refuses', () {
    expect(panelLocalFileName('a:b?.txt'), 'a_b_.txt');
    expect(panelLocalFileName('坏\uEF80名. '), '坏_名');
    expect(panelLocalFileName('..'), '_');
  });
}

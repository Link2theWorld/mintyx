import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:fl_clash/common/app_ports.dart';
import 'package:fl_clash/common/file_drop.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/desktop/desktop.dart';
import 'package:fl_clash/views/profiles/panel/desktop/desktop_apps.dart';
import 'package:fl_clash/views/profiles/panel/desktop/desktop_windows.dart';
import 'package:fl_clash/views/profiles/panel/software/files.dart';
import 'package:fl_clash/views/profiles/panel/software/files_drop.dart';
import 'package:fl_clash/views/profiles/panel/software/files_editor.dart';
import 'package:fl_clash/views/profiles/panel/software/files_entries.dart';
import 'package:fl_clash/views/profiles/panel/software/files_navigation.dart';
import 'package:fl_clash/views/profiles/panel/software/files_transfers.dart';
import 'package:fl_clash/views/profiles/panel_server.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../helpers/fake_panel.dart';
import '../../helpers/glyph_finders.dart';
import '../../plugins/code_forge/support.dart' show initEditorNative;
import 'ops_harness.dart';

const _files = PanelFunctionApp(PanelFunction.files);

void main() {
  late FakePanels panels;
  late Directory local;

  setUpAll(initEditorNative);

  setUp(() async {
    panels = FakePanels();
    local = await Directory.systemTemp.createTemp('panel_drop');
    addTearDown(() => local.delete(recursive: true));
  });

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    fileDropPort = FileDrop();
    addTearDown(() => fileDropPort = null);
  });

  String made(String name, [String text = 'x']) =>
      (File(p.join(local.path, name))..writeAsStringSync(text)).path;

  /// Speaks as the runner does.
  Future<bool> native(
    WidgetTester tester,
    String method, [
    Offset at = Offset.zero,
    List<String>? paths,
  ]) async {
    const codec = StandardMethodCodec();
    final reply = Completer<ByteData?>();
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'com.follow.clash/file_drop',
      codec.encodeMethodCall(
        MethodCall(method, {'x': at.dx, 'y': at.dy, 'paths': ?paths}),
      ),
      reply.complete,
    );
    return codec.decodeEnvelope((await reply.future)!) as bool;
  }

  Future<bool> over(WidgetTester tester, Offset at) async {
    final takes = await native(tester, 'over', at);
    await tester.pump();
    return takes;
  }

  Future<void> settleFiles(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<bool> drop(WidgetTester tester, Offset at, List<String> paths) async {
    final taken = await native(tester, 'drop', at, paths);
    await settleFiles(tester);
    return taken;
  }

  /// Lets an upload that went well leave the list.
  Future<void> finish(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  }

  Finder entry(String name) => find.descendant(
    of: find.byType(PanelFileEntries),
    matching: find.text(name),
  );

  Offset blank(WidgetTester tester) =>
      tester.getBottomRight(find.byType(PanelFileDropArea)) -
      const Offset(60, 60);

  PanelDropSpot? spot(WidgetTester tester) {
    final area = find.byType(PanelFileDropArea);
    final framed = tester
        .widgetList<DecoratedBox>(
          find.descendant(of: area, matching: find.byType(DecoratedBox)),
        )
        .firstWhere((box) => box.position == DecorationPosition.foreground);
    final side =
        ((framed.decoration as ShapeDecoration).shape
                as RoundedSuperellipseBorder)
            .side;
    if (side != BorderSide.none) {
      return (into: null);
    }
    final into = tester
        .widget<PanelFileEntries>(find.byType(PanelFileEntries))
        .dropInto;
    return into == null ? null : (into: into);
  }

  Future<void> pumpFiles(WidgetTester tester) =>
      pumpOpsPage(tester, panels, const PanelFilesView(serverId: 'tokyo'));

  Future<PanelWindows> pumpDesktop(WidgetTester tester) async {
    await pumpOpsPage(
      tester,
      panels,
      PanelServerView(serverId: 'tokyo'),
      size: const Size(1360, 860),
    );
    final windows = tester
        .widget<PanelDesktop>(find.byType(PanelDesktop))
        .windows;
    windows.open(_files);
    await tester.pumpAndSettle();
    return windows;
  }

  testWidgets('files let go over the empty part go to the folder that shows, '
      'which says so while they are held', (tester) async {
    await pumpFiles(tester);
    expect(spot(tester), isNull);
    expect(await over(tester, blank(tester)), isTrue);
    expect(spot(tester), (into: null));
    expect(
      await drop(tester, blank(tester), [made('旅行.mp4'), made('账单.pdf')]),
      isTrue,
    );
    expect(spot(tester), isNull);
    expect(panels.uploads.keys, {'/root/旅行.mp4', '/root/账单.pdf'});
    await finish(tester);
  });

  testWidgets('over a folder they go into it, and over a file into the folder '
      'both are in', (tester) async {
    await pumpFiles(tester);
    final folder = tester.getCenter(entry('照片备份'));
    expect(await over(tester, folder), isTrue);
    expect(spot(tester), (into: '照片备份'));
    final file = tester.getCenter(entry('backup.sh'));
    expect(await over(tester, file), isTrue);
    expect(spot(tester), (into: null));
    await native(tester, 'leave');
    await tester.pump();
    expect(spot(tester), isNull);

    expect(await drop(tester, folder, [made('猫.jpg')]), isTrue);
    expect(panels.uploads.keys, {'/root/照片备份/猫.jpg'});
    await finish(tester);
  });

  testWidgets('a name the folder has is asked about, in that folder too', (
    tester,
  ) async {
    await pumpFiles(tester);
    await drop(tester, tester.getCenter(entry('照片备份')), [
      made('春节.jpg'),
      made('猫.jpg'),
    ]);
    expect(find.text('“春节.jpg” is already here.'), findsOneWidget);
    expect(panels.uploads, isEmpty);
    await tester.tap(find.text('Rename and upload'));
    await settleFiles(tester);
    expect(panels.uploads.keys, {'/root/照片备份/春节 2.jpg', '/root/照片备份/猫.jpg'});
    await finish(tester);
  });

  testWidgets('many at once wait their turn like any upload', (tester) async {
    await pumpFiles(tester);
    final gates = [
      for (var i = 0; i < 5; i++)
        panels.gates['Tokyo upload /root/$i.jpg'] = Completer<void>(),
    ];
    await drop(tester, blank(tester), [
      for (var i = 0; i < 5; i++) made('$i.jpg'),
    ]);
    expect(
      find.descendant(
        of: find.byType(PanelTransferBar),
        matching: find.text('Waiting'),
      ),
      findsWidgets,
    );
    expect(
      panels.requests.where((call) => call.startsWith('Tokyo upload')),
      hasLength(2),
    );
    for (final gate in gates) {
      gate.complete();
    }
    await settleFiles(tester);
    await settleFiles(tester);
    expect(panels.uploads, hasLength(5));
    await finish(tester);
  });

  group('what is no plain file is named for what it is', () {
    Future<void> refused(
      WidgetTester tester,
      List<String> paths,
      String note,
    ) async {
      await pumpFiles(tester);
      await drop(tester, blank(tester), paths);
      expect(find.textContaining(note), findsOneWidget);
      expect(panels.uploads, isEmpty);
      await tester.pumpAndSettle();
    }

    testWidgets('a folder', (tester) async {
      final folder = Directory(p.join(local.path, '照片'))..createSync();
      await refused(tester, [folder.path], "A folder can't be uploaded");
    });

    testWidgets('a Windows shortcut', (tester) async {
      await refused(tester, [made('照片.LNK')], 'only a shortcut');
    });

    testWidgets('a macOS alias', (tester) async {
      final alias = File(p.join(local.path, '照片替身'))
        ..writeAsBytesSync([
          ...'book'.codeUnits,
          0,
          0,
          0,
          0,
          ...'mark'.codeUnits,
          0,
        ]);
      await refused(tester, [alias.path], 'only a shortcut');
    }, skip: Platform.isWindows);

    testWidgets('a link', (tester) async {
      final link = Link(p.join(local.path, '链接'))..createSync(made('原件'));
      await refused(tester, [link.path], 'only a shortcut');
    }, skip: Platform.isWindows);

    testWidgets('one that is gone', (tester) async {
      await refused(tester, [
        p.join(local.path, '没了.txt'),
        '',
      ], 'no longer where it was');
    });
  });

  test('a file the cloud holds for Windows, which Dart calls a link, is a '
      'plain one', () async {
    final path = made('报告.docx');
    final sorted = await IOOverrides.runZoned(
      () => sortPanelDrop([path]),
      fseGetType: (_, followLinks) async =>
          followLinks ? FileSystemEntityType.file : FileSystemEntityType.link,
    );
    expect(sorted.issues, isEmpty);
    expect(sorted.files.single.path, path);
  });

  testWidgets('the plain files among others go up all the same, an empty one '
      'too', (tester) async {
    await pumpFiles(tester);
    final folder = Directory(p.join(local.path, '照片'))..createSync();
    await drop(tester, blank(tester), [
      folder.path,
      made('空.txt', ''),
      p.join(local.path, '没了.txt'),
      made('猫.jpg'),
    ]);
    expect(find.textContaining('2 of these were not uploaded'), findsOneWidget);
    expect(panels.uploads.keys, {'/root/空.txt', '/root/猫.jpg'});
    await finish(tester);
  });

  testWidgets('beside the listing, or over what the system keeps to itself, '
      'nothing is taken', (tester) async {
    panels.folders['/'] = const [PanelFileEntry(name: 'proc', kind: 'dir')];
    await pumpFiles(tester);
    final paths = [made('猫.jpg')];
    final beside = tester.getCenter(find.byType(PanelFileSidebar));
    expect(await over(tester, beside), isFalse);
    expect(await drop(tester, beside, paths), isFalse);
    await tester.tap(find.byTooltip('Up one level'));
    await tester.pumpAndSettle();
    final proc = tester.getCenter(entry('proc'));
    expect(await over(tester, proc), isFalse);
    expect(spot(tester), isNull);
    expect(await drop(tester, proc, paths), isFalse);
    expect(panels.uploads, isEmpty);
  });

  testWidgets('with nothing to take them, files are refused', (tester) async {
    await tester.pumpWidget(const SizedBox());
    expect(await native(tester, 'over', const Offset(10, 10)), isFalse);
    expect(
      await native(tester, 'drop', const Offset(10, 10), [made('猫.jpg')]),
      isFalse,
    );
  });

  testWidgets('under a dialog or the editor nothing is taken', (tester) async {
    await pumpFiles(tester);
    final at = blank(tester);
    final paths = [made('猫.jpg')];
    expect(await over(tester, at), isTrue);
    await tester.tap(find.widgetWithGlyph(IconButton, AppGlyphs.folderAdd));
    await tester.pumpAndSettle();
    expect(find.byType(InputDialog), findsOneWidget);
    expect(await over(tester, at), isFalse);
    expect(await drop(tester, at, paths), isFalse);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(await over(tester, at), isTrue);
    await native(tester, 'leave');

    final text = tester.getCenter(entry('backup.sh'));
    await tester.tapAt(text);
    await settleFiles(tester);
    expect(find.byType(PanelFileEditor), findsOneWidget);
    expect(await over(tester, at), isFalse);
    expect(await drop(tester, at, paths), isFalse);
    expect(panels.uploads, isEmpty);
  });

  testWidgets('a yes given before a dialog came up or the window closed, went '
      'behind or shrank is not held to', (tester) async {
    final windows = await pumpDesktop(tester);
    final at = blank(tester);
    final paths = [made('猫.jpg')];
    expect(await over(tester, at), isTrue);
    await tester.tap(find.byTooltip('New folder'));
    expect(await drop(tester, at, paths), isFalse);
    await tester.pumpAndSettle();
    expect(find.byType(InputDialog), findsOneWidget);
    expect(await over(tester, at), isFalse);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(await over(tester, at), isTrue);
    windows.minimize(windows.windowOf(_files)!);
    expect(await drop(tester, at, paths), isFalse);
    await tester.pumpAndSettle();
    windows.focus(windows.windowOf(_files)!);
    await tester.pumpAndSettle();

    expect(await over(tester, at), isTrue);
    windows.open(const PanelFunctionApp(PanelFunction.overview));
    expect(await drop(tester, at, paths), isFalse);
    await tester.pumpAndSettle();
    expect(await over(tester, at), isFalse);
    windows.focus(windows.windowOf(_files)!);
    await tester.pumpAndSettle();

    expect(await over(tester, at), isTrue);
    windows.close(windows.windowOf(_files)!);
    expect(await drop(tester, at, paths), isFalse);
    await tester.pumpAndSettle();
    expect(find.byType(PanelFilesView), findsNothing);
    expect(await drop(tester, at, paths), isFalse);
    expect(panels.uploads, isEmpty);
  });

  testWidgets('while the server is out of reach nothing is taken', (
    tester,
  ) async {
    final windows = await pumpDesktop(tester);
    expect(windows.focused?.app, _files);
    final at = blank(tester);
    final paths = [made('猫.jpg')];
    expect(await over(tester, at), isTrue);
    panels.failures['Tokyo'] = DioException.connectionError(
      requestOptions: RequestOptions(),
      reason: '',
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(PanelFilesView)),
    );
    container.invalidate(panelOverviewProvider('tokyo'));
    await settleFiles(tester);
    for (var i = 0; i < 40; i++) {
      expect(await over(tester, at), isFalse, reason: 'after $i s');
      await tester.pump(const Duration(seconds: 1));
    }
    expect(await drop(tester, at, paths), isFalse);
    panels.failures.clear();
    container.invalidate(panelOverviewProvider('tokyo'));
    await settleFiles(tester);
    expect(await over(tester, at), isTrue);
    expect(await drop(tester, at, paths), isTrue);
    expect(panels.uploads.keys, {'/root/猫.jpg'});
    await finish(tester);
  });

  testWidgets('holding files over the listing leaves the pick as it was', (
    tester,
  ) async {
    await pumpFiles(tester);
    String? picked() =>
        tester.widget<PanelFileEntries>(find.byType(PanelFileEntries)).selected;
    final before = picked();
    await over(tester, tester.getCenter(entry('下载')));
    expect(picked(), before);
    await native(tester, 'leave');
    await tester.pump();
    expect(spot(tester), isNull);
  });
}

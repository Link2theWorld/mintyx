import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:cross_file/cross_file.dart';
import 'package:drift/native.dart';
import 'package:file_picker/file_picker.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/panel.dart';
import 'package:fl_clash/common/panel_backup.dart';
import 'package:fl_clash/common/panel_pairing_issue.dart';
import 'package:fl_clash/common/secret_store.dart';
import 'package:fl_clash/database/database.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/features/form/form.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/app.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:fl_clash/providers/database.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/panel_backup.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/ui.dart';
import 'package:fl_clash/views/backup_and_restore.dart';
import 'package:fl_clash/views/backup_pairings.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';

import '../helpers/app_paths.dart';
import '../helpers/fake_panel.dart';
import '../helpers/host_scaffold.dart';
import '../helpers/preferences.dart';
import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';

const _cheap = PanelPairingsKdf(memoryKiB: 64, iterations: 1, parallelism: 1);
const _password = 'long enough';

final _ssh = PanelServer(
  id: 'tokyo',
  name: 'Tokyo',
  transport: PanelTransport.ssh,
  sshHost: '203.0.113.7',
  sshUser: 'mintyx-link',
  sshHostKey: fakeSshHostKey,
  panelAddress: '127.0.0.1:8088',
);

const _direct = PanelServer(
  id: 'home',
  name: 'Home',
  url: 'https://panel.example.com',
  fingerprint: fakePanelCertificate,
);

const _osaka = PanelServer(
  id: 'osaka',
  name: 'Osaka',
  url: 'https://osaka.example.com',
  fingerprint: fakePanelCertificate,
);

final _secret = const PanelSecrets(token: fakePanelToken).encode();

const _dav = DAVProps(
  uri: 'https://dav.example.com/remote',
  user: 'alice',
  password: 'secret',
  fileName: 'custom.zip',
);

/// Keeps what Backup saves and hands Restore the file in [picked].
class _Picker extends FilePickerPlatform {
  final saved = <Uint8List>[];
  File? picked;

  @override
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
    String? dialogTitle,
    String? initialDirectory,
    Function(FilePickerStatus)? onFileSaving,
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    saved.add(bytes);
    return Uri(scheme: 'memory', path: fileName);
  }

  @override
  Future<PlatformFile?> pickFile({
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
  }) async => switch (picked) {
    final file? => _PickedFile(file),
    null => null,
  };
}

final class _PickedFile extends PlatformFile {
  _PickedFile(this._file);

  final File _file;

  @override
  String get name => basename(_file.path);

  @override
  Uri get uri => _file.uri;

  @override
  XFile get xFile => XFile(_file.path);

  @override
  int? lengthSync() => null;

  @override
  Future<int?> length() => _file.length();

  @override
  Future<Uint8List> readAsBytes() => _file.readAsBytes();

  @override
  Stream<Uint8List> readAsByteStream() =>
      _file.openRead().map(Uint8List.fromList);
}

/// A WebDAV server in memory, which every HTTP request reaches instead.
class _Dav extends HttpOverrides {
  final files = <String, Uint8List>{};

  @override
  HttpClient createHttpClient(SecurityContext? context) => _DavClient(this);
}

class _DavClient extends Fake implements HttpClient {
  _DavClient(this._dav);

  final _Dav _dav;

  @override
  Duration idleTimeout = Duration.zero;

  @override
  Duration? connectionTimeout;

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async =>
      _DavRequest(_dav, method, url.path);

  @override
  void close({bool force = false}) {}
}

class _DavRequest extends Fake implements HttpClientRequest {
  _DavRequest(this._dav, this.method, this._path);

  final _Dav _dav;
  final String _path;
  final _body = BytesBuilder();

  @override
  final String method;

  @override
  final HttpHeaders headers = _DavHeaders();

  @override
  bool followRedirects = true;

  @override
  int maxRedirects = 5;

  @override
  bool persistentConnection = true;

  @override
  Future<void> addStream(Stream<List<int>> stream) => stream.forEach(_body.add);

  @override
  Future<HttpClientResponse> close() async {
    switch (method) {
      case 'PUT':
        _dav.files[_path] = _body.takeBytes();
        return _DavResponse(201);
      case 'GET':
        final file = _dav.files[_path];
        return file == null ? _DavResponse(404) : _DavResponse(200, file);
      default:
        return _DavResponse(200);
    }
  }
}

class _DavHeaders extends Fake implements HttpHeaders {
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {}

  @override
  void forEach(void Function(String name, List<String> values) action) {}
}

class _DavResponse extends Stream<List<int>> implements HttpClientResponse {
  _DavResponse(this.statusCode, [Uint8List? body])
    : _body = body ?? Uint8List(0);

  final Uint8List _body;

  @override
  final int statusCode;

  @override
  String get reasonPhrase => '';

  @override
  HttpHeaders get headers => _DavHeaders();

  @override
  bool get isRedirect => false;

  @override
  List<RedirectInfo> get redirects => const [];

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => Stream<List<int>>.value(_body).listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProviderContainer container;
  late FakeSecretStore store;
  late FakePanels panels;

  void useContainer({required SecretStore? secrets}) {
    container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(TestProfiles.new),
        secretStoreProvider.overrideWithValue(secrets),
        panelApiFactoryProvider.overrideWithValue(panels.create),
        panelPairingsKdfProvider.overrideWithValue(_cheap),
      ],
    );
    globalState.container = container;
    container.read(viewSizeProvider.notifier).value = const Size(1200, 1400);
    container.listen(davSettingProvider, (_, _) {}, fireImmediately: true);
  }

  setUp(() {
    store = FakeSecretStore();
    panels = FakePanels();
    useContainer(secrets: store);
  });

  tearDown(() => container.dispose());

  void useLargeView(WidgetTester tester) {
    tester.view.physicalSize = const Size(1200, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> pumpOpener(
    WidgetTester tester,
    Future<void> Function(BuildContext context) open,
  ) async {
    useLargeView(tester);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TestApp(
          child: Builder(
            builder: (context) => HostScaffold(
              body: TextButton(
                onPressed: () => open(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Finder field(String title) => find.descendant(
    of: find.widgetWithText(FormRow, title),
    matching: find.byType(TextFormField),
  );

  Finder banner(String message) => find.descendant(
    of: find.byType(ErrorBanner),
    matching: find.text(message),
  );

  bool switchedOn(WidgetTester tester) => tester
      .widget<Switch>(
        find.descendant(
          of: find.byType(BackupPairingsForm),
          matching: find.byType(Switch),
        ),
      )
      .value;

  group('BackupPairingsForm', () {
    late List<BackupPairingsChoice?> chosen;

    setUp(() => chosen = []);

    Future<void> pumpForm(WidgetTester tester) => pumpOpener(
      tester,
      (context) async => chosen.add(
        await showFormSheet<BackupPairingsChoice>(
          context: context,
          builder: (_) => const BackupPairingsForm(),
        ),
      ),
    );

    Future<void> submit(WidgetTester tester) async {
      await tester.tap(
        find.widgetWithText(TextButton, currentAppLocalizations.backup),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('leaves the pairings out unless asked', (tester) async {
      await pumpForm(tester);
      final l = currentAppLocalizations;

      expect(switchedOn(tester), isFalse);
      expect(find.text(l.backupPassword), findsNothing);
      await submit(tester);

      expect(chosen.single?.password, isNull);
      expect(chosen.single, isNotNull);
    });

    testWidgets('takes a password of eight characters typed twice', (
      tester,
    ) async {
      await pumpForm(tester);
      final l = currentAppLocalizations;
      await tester.tap(find.text(l.backupPanelPairings));
      await tester.pumpAndSettle();

      await tester.enterText(field(l.backupPassword), 'seven c');
      await tester.enterText(field(l.backupPasswordRepeat), 'seven c');
      await submit(tester);
      expect(banner(l.backupPasswordShort), findsOneWidget);

      await tester.enterText(field(l.backupPassword), _password);
      await tester.enterText(field(l.backupPasswordRepeat), 'long enougH');
      await submit(tester);
      expect(banner(l.backupPasswordMismatch), findsOneWidget);
      expect(chosen, isEmpty);

      await tester.enterText(field(l.backupPasswordRepeat), _password);
      await submit(tester);

      final password = chosen.single!.password!;
      expect('$password', isNot(contains(_password)));
      final opened = await tester.runAsync(() async {
        final staging = Directory.systemTemp.createTempSync('backup-form-');
        try {
          final documents = await buildPanelBackupDocuments(
            servers: [_direct],
            entries: [PanelBackupEntry(server: _direct, secret: _secret)],
            password: password,
            kdf: _cheap,
          );
          for (final MapEntry(:key, :value) in documents.entries) {
            File(join(staging.path, key)).writeAsStringSync(value);
          }
          final contents = await readPanelBackup(staging.path);
          return await openPanelPairings(
            contents.sealed!,
            BackupPassword(_password),
          );
        } finally {
          staging.deleteSync(recursive: true);
        }
      });
      expect(opened!.single.secret, _secret);
    });

    testWidgets('starts switched off every time', (tester) async {
      await pumpForm(tester);
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(switchedOn(tester), isTrue);
      Navigator.of(tester.element(find.byType(BackupPairingsForm))).pop();
      await tester.pumpAndSettle();

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(switchedOn(tester), isFalse);
      expect(chosen, [null]);
    });
  });

  group('PanelPairingsUnlockDialog', () {
    late List<List<PanelBackupEntry>?> results;
    late List<String> attempts;

    setUp(() {
      results = [];
      attempts = [];
    });

    Future<void> pumpDialog(
      WidgetTester tester,
      Future<List<PanelBackupEntry>> Function() open,
    ) => pumpOpener(
      tester,
      (context) async => results.add(
        await showDialog<List<PanelBackupEntry>>(
          context: context,
          builder: (_) => PanelPairingsUnlockDialog(
            open: (password) {
              attempts.add('$password');
              return open();
            },
          ),
        ),
      ),
    );

    Future<void> press(WidgetTester tester, String label) async {
      await tester.tap(find.widgetWithText(TextButton, label));
      await tester.pumpAndSettle();
    }

    Future<void> unlockWith(WidgetTester tester, String password) async {
      await tester.enterText(find.byType(SecretTextFormField), password);
      await press(tester, currentAppLocalizations.restore);
    }

    testWidgets('says only that a password is wrong, then opens', (
      tester,
    ) async {
      final entries = [PanelBackupEntry(server: _direct, secret: _secret)];
      var tries = 0;
      await pumpDialog(tester, () async {
        if (tries++ == 0) {
          throw const BackupException(BackupFailure.wrongPassword);
        }
        return entries;
      });
      final l = currentAppLocalizations;

      await unlockWith(tester, 'wrong horse');

      expect(find.text(l.backupPasswordWrong), findsOneWidget);
      expect(find.text(l.invalidBackupFile), findsNothing);
      expect(results, isEmpty);

      await unlockWith(tester, _password);

      expect(results, [entries]);
      expect(attempts, hasLength(2));
      expect(attempts.join(), isNot(contains('horse')));
    });

    testWidgets('a damaged backup is named as such', (tester) async {
      await pumpDialog(
        tester,
        () async => throw const BackupException(BackupFailure.invalid),
      );

      await unlockWith(tester, _password);

      expect(find.text(currentAppLocalizations.invalidBackupFile), findsOne);
      expect(results, isEmpty);
    });

    testWidgets('asks for a password before trying one', (tester) async {
      await pumpDialog(tester, () async => fail('opened'));
      final l = currentAppLocalizations;

      await press(tester, l.restore);

      expect(find.text(l.emptyTip(l.backupPassword)), findsOneWidget);
      expect(attempts, isEmpty);
    });

    testWidgets('holds every button while it opens', (tester) async {
      final opening = Completer<List<PanelBackupEntry>>();
      await pumpDialog(tester, () => opening.future);
      final l = currentAppLocalizations;
      await tester.enterText(find.byType(SecretTextFormField), _password);
      await tester.tap(find.widgetWithText(TextButton, l.restore));
      await tester.pump();

      for (final label in [l.cancel, l.restorePanelPairingsSkip, l.restore]) {
        expect(
          tester
              .widget<TextButton>(find.widgetWithText(TextButton, label))
              .onPressed,
          isNull,
          reason: label,
        );
      }

      opening.complete(const []);
      await tester.pumpAndSettle();
      expect(results, [isEmpty]);
    });

    testWidgets('skip restores without the pairings, cancel backs out', (
      tester,
    ) async {
      await pumpDialog(tester, () async => fail('opened'));
      final l = currentAppLocalizations;

      await press(tester, l.restorePanelPairingsSkip);
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await press(tester, l.cancel);

      expect(results, [isEmpty, isNull]);
      expect(attempts, isEmpty);
    });
  });

  group('restoreSummary', () {
    setUp(() => loadAppLocalizations(const Locale('en')));

    test('a backup without servers reads as before', () {
      final l = currentAppLocalizations;

      expect(restoreSummary(l, PanelRestoreReport.none), l.restoreSuccess);
    });

    test('names what works and how to pair the rest again', () {
      final l = currentAppLocalizations;
      final osaka = _direct.copyWith(id: 'osaka', name: 'Osaka');
      final report = PanelRestoreReport(
        added: 3,
        refilled: 1,
        replaced: 1,
        kept: 1,
        working: [_direct.copyWith(id: 'nara', name: 'Nara')],
        needsPairing: [
          (server: _ssh, issue: PanelPairingIssue.missing),
          (server: _direct, issue: PanelPairingIssue.rejected),
        ],
        unreachable: [osaka],
        notices: const {PanelRestoreNotice.unreadable},
      );

      expect(
        restoreSummary(l, report),
        [
          l.restoreSuccess,
          [
            '3 servers were added back.',
            '1 server already on this computer got its missing pairing back.',
            l.panelRestoreReplaced(1),
            '1 of them works.',
            '1 server was already on this computer and was left as it was.',
            l.panelRestoreUnreadable,
          ].join('\n'),
          [
            'Tokyo · ${l.panelNeedsPairing}',
            l.panelNeedsPairingSsh('203.0.113.7', '22'),
            l.panelRepairTerminal,
            panelRepairCommand(_ssh),
          ].join('\n'),
          [
            'Home · ${l.panelNeedsPairing}',
            l.panelNeedsPairingDirect,
          ].join('\n'),
          'Osaka · ${l.panelUnreachable}',
        ].join('\n\n'),
      );
      expect(
        panelRepairCommand(_ssh),
        startsWith('mintyx-deploy myntra -host 203.0.113.7 '),
      );
    });

    test('a newer backup and a failed save say so', () {
      final l = currentAppLocalizations;

      expect(
        restoreSummary(
          l,
          const PanelRestoreReport(
            notices: {PanelRestoreNotice.newer, PanelRestoreNotice.saveFailed},
          ),
        ),
        [
          l.restoreSuccess,
          [l.panelRestoreNewer, l.panelListSaveFailed].join('\n'),
        ].join('\n\n'),
      );
    });
  });

  group('BackupAndRestore', () {
    late Directory home;
    late _Picker picker;

    setUpAll(() async {
      home = Directory.systemTemp.createTempSync('backup-pairings-page-');
      await useAppPaths(home);
    });

    tearDownAll(() => home.deleteSync(recursive: true));

    setUp(() {
      final previous = FilePickerPlatform.instance;
      picker = _Picker();
      FilePickerPlatform.instance = picker;
      addTearDown(() => FilePickerPlatform.instance = previous);
      final testDatabase = Database(NativeDatabase.memory());
      database = testDatabase;
      addTearDown(testDatabase.close);
    });

    Future<void> pumpPage(
      WidgetTester tester, {
      List<PanelServer>? servers,
      DAVProps? dav,
    }) async {
      useLargeView(tester);
      await mockPreferences({
        'version': 1,
        'panel_servers': json.encode(servers ?? [_ssh]),
      });
      if (dav != null) {
        container.read(davSettingProvider.notifier).update((_) => dav);
      }
      container.read(panelServersProvider);
      await tester.runAsync(pumpEventQueue);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const TestApp(child: BackupAndRestore()),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> backUpAndClose(WidgetTester tester, Finder button) async {
      await tester.tap(button);
      await tester.pumpAndSettle();

      expect(find.byType(BackupPairingsForm), findsOneWidget);
      expect(switchedOn(tester), isFalse);

      Navigator.of(tester.element(find.byType(BackupPairingsForm))).pop();
      await tester.pumpAndSettle();
    }

    testWidgets('asks about pairings before a local backup', (tester) async {
      await pumpPage(tester);

      final backups = find.text(currentAppLocalizations.backup);
      expect(backups, findsOneWidget);

      await backUpAndClose(tester, backups);

      expect(find.byType(BackupPairingsForm), findsNothing);
      expect(picker.saved, isEmpty);
      expect(container.read(loadingProvider(LoadingTag.backup_restore)), false);
    });

    testWidgets('asks the same before a WebDAV backup', (tester) async {
      await pumpPage(tester, dav: _dav);
      final backups = find.text(currentAppLocalizations.backup);
      expect(backups, findsNWidgets(2));

      await backUpAndClose(tester, backups.first);

      expect(container.read(loadingProvider(LoadingTag.backup_restore)), false);
    });

    /// Pumps while the file and isolate work the page started runs for real.
    Future<void> waitFor(WidgetTester tester, Finder finder) async {
      for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pump(const Duration(milliseconds: 500));
      expect(finder, findsWidgets);
    }

    Finder alert(String text) => find.textContaining(text, findRichText: true);

    String alertText(WidgetTester tester) => tester
        .widget<SelectableText>(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(SelectableText),
          ),
        )
        .textSpan!
        .toPlainText();

    Iterable<String> namesIn(List<int> archive) =>
        ZipDecoder().decodeBytes(archive).files.map((file) => file.name);

    Future<void> backUpWithPairings(WidgetTester tester, Finder button) async {
      final l = currentAppLocalizations;
      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.tap(find.text(l.backupPanelPairings));
      await tester.pumpAndSettle();
      await tester.enterText(field(l.backupPassword), _password);
      await tester.enterText(field(l.backupPasswordRepeat), _password);
      await tester.tap(find.widgetWithText(TextButton, l.backup));
      await waitFor(tester, alert(l.backupSuccess));
      await tester.tap(find.widgetWithText(TextButton, l.confirm));
      await tester.pumpAndSettle();
    }

    /// Leaves this computer with only [_osaka] and a leftover under [server].
    Future<void> forget(WidgetTester tester, PanelServer server) async {
      final servers = container.read(panelServersProvider.notifier);
      await tester.runAsync(() async {
        await servers.remove(server.id);
        await servers.put(_osaka);
      });
      store.secrets
        ..clear()
        ..[_osaka.id] = _secret
        ..[server.id] = 'stale';
    }

    Future<void> restoreWithPassword(WidgetTester tester, Finder button) async {
      final l = currentAppLocalizations;
      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.tap(find.text(l.restoreAllData));
      await waitFor(tester, find.byType(PanelPairingsUnlockDialog));
      final unlock = find.descendant(
        of: find.byType(PanelPairingsUnlockDialog),
        matching: find.widgetWithText(TextButton, l.restore),
      );

      final servers = container.read(panelServersProvider);
      final secrets = Map.of(store.secrets);

      await tester.enterText(find.byType(SecretTextFormField), 'wrong horse');
      await tester.tap(unlock);
      await waitFor(tester, find.text(l.backupPasswordWrong));
      expect(container.read(panelServersProvider), servers);
      expect(await tester.runAsync(preferences.getPanelServers), servers);
      expect(store.secrets, secrets);

      await tester.enterText(find.byType(SecretTextFormField), _password);
      await tester.tap(unlock);
      await waitFor(tester, alert(l.restoreSuccess));
    }

    testWidgets('a local backup brings the pairings back', (tester) async {
      store.secrets[_direct.id] = _secret;
      await pumpPage(tester, servers: [_direct]);
      final l = currentAppLocalizations;

      await backUpWithPairings(tester, find.text(l.backup));
      final archive = picker.saved.single;
      expect(namesIn(archive), contains(panelPairingsEntryName));
      await forget(tester, _direct);
      picker.picked = File(join(home.path, 'picked.zip'))
        ..writeAsBytesSync(archive);
      await restoreWithPassword(tester, find.text(l.restore));

      expect(
        alertText(tester),
        restoreSummary(
          l,
          const PanelRestoreReport(added: 1, working: [_direct]),
        ),
      );
      expect(container.read(panelServersProvider), [_osaka, _direct]);
      expect(store.secrets, {_osaka.id: _secret, _direct.id: _secret});
    });

    testWidgets('a WebDAV backup brings them back the same way', (
      tester,
    ) async {
      final dav = _Dav();
      final previous = HttpOverrides.current;
      HttpOverrides.global = dav;
      addTearDown(() => HttpOverrides.global = previous);
      store.secrets[_direct.id] = _secret;
      await pumpPage(tester, servers: [_direct], dav: _dav);
      final l = currentAppLocalizations;

      await backUpWithPairings(tester, find.text(l.backup).first);
      expect(
        namesIn(dav.files.values.single),
        contains(panelPairingsEntryName),
      );
      await forget(tester, _direct);
      await restoreWithPassword(tester, find.text(l.restore).first);

      expect(
        alertText(tester),
        restoreSummary(
          l,
          const PanelRestoreReport(added: 1, working: [_direct]),
        ),
      );
      expect(container.read(panelServersProvider), [_osaka, _direct]);
      expect(store.secrets, {_osaka.id: _secret, _direct.id: _secret});
    });

    for (final (reason, secrets) in [
      ('nothing is paired', true),
      ('no secret can be kept', false),
    ]) {
      testWidgets('backs up without asking when $reason', (tester) async {
        if (!secrets) {
          container.dispose();
          useContainer(secrets: null);
        }
        await pumpPage(tester, servers: secrets ? const [] : [_direct]);
        final l = currentAppLocalizations;

        await tester.tap(find.text(l.backup));
        await tester.pump();
        expect(find.byType(BackupPairingsForm), findsNothing);
        await waitFor(tester, alert(l.backupSuccess));

        expect(
          namesIn(picker.saved.single),
          isNot(contains(panelPairingsEntryName)),
        );
      });
    }
  });
}

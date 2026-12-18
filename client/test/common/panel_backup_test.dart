import 'dart:convert';
import 'dart:io';

import 'package:fl_clash/common/backup.dart';
import 'package:fl_clash/common/input_limits.dart';
import 'package:fl_clash/common/panel.dart';
import 'package:fl_clash/common/panel_backup.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';

import '../helpers/fake_panel.dart';

const _cheap = PanelPairingsKdf(memoryKiB: 64, iterations: 1, parallelism: 1);

/// One character the group dialog counts, 11 UTF-16 units.
const _family = '\u{1F468}\u200D\u{1F469}\u200D\u{1F467}\u200D\u{1F466}';

/// A kiss with two skin tones, 15 units, the longest emoji.
const _kiss =
    '\u{1F469}\u{1F3FB}\u200D\u2764\uFE0F\u200D\u{1F48B}\u200D\u{1F468}\u{1F3FC}';

final _ssh = PanelServer(
  id: '1700000000000000abcdefgh',
  name: 'Tokyo',
  transport: PanelTransport.ssh,
  sshHost: '203.0.113.7',
  sshUser: 'mintyx-link',
  sshHostKey: fakeSshHostKey,
  panelAddress: '127.0.0.1:8088',
  visitorProfiles: const {3: 12},
);

const _direct = PanelServer(
  id: '1700000000000001abcdefgh',
  name: 'Home',
  url: 'https://panel.example.com',
  fingerprint: fakePanelCertificate,
);

final _sshSecret = PanelSecrets(
  token: fakePanelToken,
  privateKey: fakeSshPrivateKey,
).encode();

final _directSecret = const PanelSecrets(token: fakePanelToken).encode();

List<PanelBackupEntry> get _entries => [
  PanelBackupEntry(server: _ssh, secret: _sshSecret),
  PanelBackupEntry(server: _direct, secret: _directSecret),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;

  setUp(() {
    root = Directory.systemTemp.createTempSync('panel_backup_test');
    addTearDown(() => root.deleteSync(recursive: true));
  });

  Future<Map<String, String>> documents({
    List<PanelServer>? servers,
    List<PanelBackupEntry>? entries,
    String? password = 'correct horse',
  }) => buildPanelBackupDocuments(
    servers: servers ?? [_ssh, _direct],
    entries: entries ?? _entries,
    password: password == null ? null : BackupPassword(password),
    kdf: _cheap,
  );

  Future<PanelBackupContents> read(Map<String, String> documents) async {
    final staging = Directory(join(root.path, 'staging'))..createSync();
    for (final MapEntry(key: name, value: content) in documents.entries) {
      File(join(staging.path, name)).writeAsStringSync(content);
    }
    return readPanelBackup(staging.path);
  }

  Map<String, Object?> pairingsOf(Map<String, String> documents) =>
      json.decode(documents[panelPairingsEntryName]!) as Map<String, Object?>;

  test('opens with its password the secrets it sealed', () async {
    final contents = await read(await documents());

    expect(contents.servers, [_ssh, _direct]);
    expect(contents.notices, isEmpty);
    final entries = await openPanelPairings(
      contents.sealed!,
      BackupPassword('correct horse'),
    );
    expect(entries.map((entry) => entry.server), [_ssh, _direct]);
    expect(entries.map((entry) => entry.secret), [_sshSecret, _directSecret]);
  });

  test('a wrong password says only that it is wrong', () async {
    final contents = await read(await documents());

    await expectLater(
      openPanelPairings(contents.sealed!, BackupPassword('wrong horse')),
      throwsA(
        isA<BackupException>()
            .having((e) => e.failure, 'failure', BackupFailure.wrongPassword)
            .having((e) => '$e', 'text', 'BackupException(wrongPassword)'),
      ),
    );
  });

  test('changed parameters do not open', () async {
    final sealed = await documents();
    final pairings = pairingsOf(sealed);
    (pairings['kdf'] as Map<String, Object?>)['iterations'] = 2;
    final contents = await read({
      ...sealed,
      panelPairingsEntryName: json.encode(pairings),
    });

    await expectLater(
      openPanelPairings(contents.sealed!, BackupPassword('correct horse')),
      throwsA(
        isA<BackupException>().having(
          (e) => e.failure,
          'failure',
          BackupFailure.wrongPassword,
        ),
      ),
    );
  });

  test('without a password only the server list goes in', () async {
    final unsealed = await documents(password: null);

    expect(unsealed.keys, [panelServersEntryName]);
    final listed = json.decode(unsealed[panelServersEntryName]!) as Map;
    expect(listed['format'], 1);
    expect(listed['servers'], [_ssh.toJson(), _direct.toJson()]);
  });

  test('nothing goes in without paired servers', () async {
    expect(await documents(servers: const [], entries: const []), isEmpty);
  });

  test('the documents hold no secret in the clear', () async {
    for (final content in (await documents()).values) {
      for (final secret in [
        'mtx_',
        'PRIVATE KEY',
        'privateKey',
        '"token"',
        'loginKey',
      ]) {
        expect(content, isNot(contains(secret)));
      }
    }
  });

  test('refuses hostile parameters before deriving anything', () async {
    final sealed = await documents();
    final hostile = <void Function(Map<String, Object?> pairings)>[
      (p) => (p['kdf'] as Map)['memoryKiB'] = 4 << 20,
      (p) => (p['kdf'] as Map)['iterations'] = 1000000,
      (p) => (p['kdf'] as Map)['parallelism'] = 64,
      (p) => (p['kdf'] as Map)['parallelism'] = 0,
      (p) => (p['kdf'] as Map)['memoryKiB'] = 4,
      (p) => (p['kdf'] as Map)['salt'] = base64.encode(List.filled(8, 1)),
      (p) => (p['aead'] as Map)['nonce'] = base64.encode(List.filled(12, 1)),
      (p) => p['ciphertext'] = base64.encode(List.filled((1 << 20) + 1, 1)),
      (p) => p['ciphertext'] = base64.encode(List.filled(16, 1)),
      (p) => p['ciphertext'] = 'not base64',
      (p) => (p['kdf'] as Map)['name'] = 'scrypt',
      (p) => (p['aead'] as Map)['name'] = 'aes-256-gcm',
    ];
    for (final (index, change) in hostile.indexed) {
      final pairings = pairingsOf(sealed);
      change(pairings);
      final watch = Stopwatch()..start();
      final contents = await read({
        ...sealed,
        panelPairingsEntryName: json.encode(pairings),
      });

      expect(contents.sealed, isNull, reason: 'case $index');
      expect(contents.servers, [_ssh, _direct], reason: 'case $index');
      expect(contents.notices, {PanelRestoreNotice.unreadable});
      expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
    }
  });

  test('a newer format leaves the servers out with a notice', () async {
    final sealed = await documents();
    final newerPairings = pairingsOf(sealed)..['format'] = 2;
    final newerList = {'format': 2, 'servers': <Object?>[]};

    for (final documents in [
      {...sealed, panelPairingsEntryName: json.encode(newerPairings)},
      {...sealed, panelServersEntryName: json.encode(newerList)},
    ]) {
      final contents = await read(documents);
      expect(contents.servers, isEmpty);
      expect(contents.sealed, isNull);
      expect(contents.notices, {PanelRestoreNotice.newer});
    }
  });

  test('keeps the sound records of a list that is partly broken', () async {
    final listed = {
      'format': 1,
      'servers': [
        _ssh.toJson(),
        _ssh.copyWith(id: 'other', sshHostKey: 'ssh-ed25519 AAAA').toJson(),
        _direct.copyWith(id: 'third', url: 'ftp://panel.example.com').toJson(),
        {'id': 7},
        'server',
      ],
    };

    final contents = await read({panelServersEntryName: json.encode(listed)});

    expect(contents.servers, [_ssh]);
    expect(contents.notices, {PanelRestoreNotice.unreadable});
  });

  test('keeps every group the dialog takes and drops any other, not the '
      'server', () async {
    final saved = [
      'Asia',
      '\u{1F1EF}\u{1F1F5}' * TextInputLimits.groupName,
      _family * 24,
      _kiss * TextInputLimits.groupName,
    ];
    final unsaved = [
      'a' * (TextInputLimits.groupName + 1),
      '   ',
      ' Asia',
      'a${'\u0301' * 2000}',
    ];
    final listed = {
      'format': 1,
      'servers': [
        for (final group in [...saved, ...unsaved])
          _direct.copyWith(group: group).toJson(),
      ],
    };

    final contents = await read({panelServersEntryName: json.encode(listed)});

    expect(contents.servers.map((server) => server.group), [
      ...saved,
      for (final _ in unsaved) '',
    ]);
    expect(contents.notices, isEmpty);
  });

  test('opens a sealed pairing whatever group its server was in', () async {
    final grouped = _ssh.copyWith(group: _family * 24);
    final marked = _direct.copyWith(group: 'a${'\u0301' * 2000}');
    final contents = await read(
      await documents(
        servers: [grouped, marked],
        entries: [
          PanelBackupEntry(server: grouped, secret: _sshSecret),
          PanelBackupEntry(server: marked, secret: _directSecret),
        ],
      ),
    );
    final ungrouped = marked.copyWith(group: '');

    expect(contents.servers, [grouped, ungrouped]);
    expect(contents.notices, isEmpty);
    final entries = await openPanelPairings(
      contents.sealed!,
      BackupPassword('correct horse'),
    );
    expect(entries.map((entry) => entry.server), [grouped, ungrouped]);
    expect(entries.map((entry) => entry.secret), [_sshSecret, _directSecret]);
  });

  test('keeps a server whatever the length of its name', () async {
    final named = _ssh.copyWith(name: 'Tokyo ' * 60);
    final long = _direct.copyWith(name: _kiss * 100);
    final contents = await read(
      await documents(
        servers: [named, long],
        entries: [
          PanelBackupEntry(server: named, secret: _sshSecret),
          PanelBackupEntry(server: long, secret: _directSecret),
        ],
      ),
    );

    expect(contents.servers, [named, long]);
    expect(contents.notices, isEmpty);
    final entries = await openPanelPairings(
      contents.sealed!,
      BackupPassword('correct horse'),
    );
    expect(entries.map((entry) => entry.server), [named, long]);
    expect(entries.map((entry) => entry.secret), [_sshSecret, _directSecret]);
  });

  test('a document that is not JSON is unreadable', () async {
    final contents = await read({
      panelServersEntryName: '{"format":1,',
      panelPairingsEntryName: '[]',
    });

    expect(contents.servers, isEmpty);
    expect(contents.sealed, isNull);
    expect(contents.notices, {PanelRestoreNotice.unreadable});
  });

  test('an archive without servers reads as empty', () async {
    final contents = await read(const {});

    expect(contents.servers, isEmpty);
    expect(contents.sealed, isNull);
    expect(contents.notices, isEmpty);
  });

  test('derives the key only off the UI isolate', () {
    expect(
      () => derivePanelPairingsKey(
        BackupPassword('correct horse'),
        List.filled(16, 0),
        _cheap,
      ),
      throwsA(isA<AssertionError>()),
    );
  });

  test('a password prints as redacted', () {
    final password = BackupPassword('correct horse');

    expect('$password', isNot(contains('horse')));
    expect('${_entries.first}', isNot(contains(fakePanelToken)));
  });
}

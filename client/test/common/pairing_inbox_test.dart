import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fl_clash/common/pairing_inbox.dart';
import 'package:fl_clash/common/panel.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/common/secret_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../helpers/fake_panel.dart';

const _id = '0123456789abcdef0123456789abcdef';
const _id2 = 'fedcba9876543210fedcba9876543210';

Map<String, Object?> _validBundle({
  String id = _id,
  Object? version = 1,
  Object? createdAt,
  Object? name = 'Tokyo',
  Object? host = '203.0.113.7',
  Object? port = 22,
  Object? user = 'mintyx-link',
  Object? hostKey,
  Object? privateKey,
  Object? panelAddress = '127.0.0.1:8088',
  Object? panelToken = fakePanelToken,
  Object? links = const ['vless://id@203.0.113.7:443#Tokyo'],
}) {
  return {
    'version': version,
    'id': id,
    'createdAt': createdAt ?? '2026-12-06T10:00:00Z',
    'name': name,
    'ssh': {
      'host': host,
      'port': port,
      'user': user,
      'hostKey': hostKey ?? fakeSshHostKey,
      'privateKey': privateKey ?? fakeSshPrivateKey,
    },
    'panel': {'address': panelAddress, 'token': panelToken},
    'links': links,
  };
}

void main() {
  final fixedNow = DateTime.utc(2026, 12, 6, 10, 2, 0);

  late Directory inboxDir;

  setUp(() {
    inboxDir = Directory.systemTemp.createTempSync('myntra-pairing-test-');
  });

  tearDown(() {
    if (inboxDir.existsSync()) {
      inboxDir.deleteSync(recursive: true);
    }
  });

  File writeRequest(String id, String content) {
    final temp = File(p.join(inboxDir.path, '$id.json.tmp'));
    temp.writeAsStringSync(content);
    return temp.renameSync(p.join(inboxDir.path, '$id.json'));
  }

  Map<String, Object?> readResult(String id) {
    final file = File(p.join(inboxDir.path, '$id.result.json'));
    expect(file.existsSync(), isTrue);
    expect(
      File(p.join(inboxDir.path, '$id.result.json.tmp')).existsSync(),
      isFalse,
    );
    final raw = file.readAsStringSync();
    expect(raw, isNot(contains(fakePanelToken)));
    expect(raw, isNot(contains('PRIVATE KEY')));
    return json.decode(raw) as Map<String, Object?>;
  }

  group('defaultPairingInboxDir', () {
    test('uses contract paths on Windows and macOS and null elsewhere', () {
      final win = defaultPairingInboxDir(
        environment: const {'LOCALAPPDATA': r'C:\Users\alice\AppData\Local'},
        isWindows: true,
        isMacOS: false,
      );
      expect(
        win?.path,
        p.join(r'C:\Users\alice\AppData\Local', 'Myntra', 'pairing'),
      );

      final mac = defaultPairingInboxDir(
        environment: const {'HOME': '/Users/alice'},
        isWindows: false,
        isMacOS: true,
      );
      expect(
        mac?.path,
        p.join(
          '/Users/alice',
          'Library',
          'Application Support',
          'Myntra',
          'pairing',
        ),
      );

      expect(
        defaultPairingInboxDir(
          environment: const {'HOME': '/home/alice'},
          isWindows: false,
          isMacOS: false,
        ),
        isNull,
      );
    });
  });

  group('parsePairingRequest', () {
    test(
      'accepts valid v1 requests including IPv6 panel address and empty links',
      () {
        final bytes = utf8.encode(
          json.encode(
            _validBundle(panelAddress: '[::1]:8088', links: const [], name: ''),
          ),
        );
        final parsed = parsePairingRequest(
          bytes,
          expectedId: _id,
          now: fixedNow,
        );
        expect(parsed.id, _id);
        expect(parsed.name, '203.0.113.7');
        expect(parsed.namedAfterHost, isTrue);
        expect(parsed.panelAddress, '[::1]:8088');
        expect(parsed.links, isEmpty);
        expect(parsed.sshHostKey, fakeSshHostKey);
      },
    );

    test('a request is named after its host only when its name is the host, '
        'as the host is compared', () {
      PairingRequest parse(String name, {String host = '203.0.113.7'}) =>
          parsePairingRequest(
            utf8.encode(json.encode(_validBundle(name: name, host: host))),
            expectedId: _id,
            now: fixedNow,
          );

      expect(parse('Tokyo').namedAfterHost, isFalse);
      expect(parse('203.0.113.7').namedAfterHost, isTrue);
      expect(
        parse('Tokyo.Example.com.', host: 'tokyo.example.com').namedAfterHost,
        isTrue,
      );
      expect(parse('203.0.113.7 Tokyo').namedAfterHost, isFalse);
    });

    test(
      'rejects unsupported version, expired timestamps and malformed fields',
      () {
        PairingErrorCode parseError(Map<String, Object?> bundle) {
          try {
            parsePairingRequest(
              utf8.encode(json.encode(bundle)),
              expectedId: _id,
              now: fixedNow,
            );
            fail('expected PairingInboxException');
          } on PairingInboxException catch (e) {
            return e.code;
          }
        }

        expect(
          parseError(_validBundle(version: 2)),
          PairingErrorCode.unsupported,
        );
        expect(
          parseError(_validBundle(createdAt: '2026-12-06T09:51:59Z')),
          PairingErrorCode.expired,
        );
        expect(
          parseError(_validBundle(createdAt: '2026-12-06T10:07:01Z')),
          PairingErrorCode.expired,
        );
        expect(parseError(_validBundle(id: _id2)), PairingErrorCode.invalid);
        expect(parseError(_validBundle(port: '22')), PairingErrorCode.invalid);
        expect(parseError(_validBundle(port: 0)), PairingErrorCode.invalid);
        expect(
          parseError(_validBundle(host: 'bad host')),
          PairingErrorCode.invalid,
        );
        expect(parseError(_validBundle(user: '')), PairingErrorCode.invalid);
        expect(
          parseError(_validBundle(hostKey: 'ssh-ed25519 bad')),
          PairingErrorCode.invalid,
        );
        expect(
          parseError(_validBundle(privateKey: 'not a key')),
          PairingErrorCode.invalid,
        );
        expect(
          parseError(_validBundle(panelAddress: 'http://127.0.0.1:8088')),
          PairingErrorCode.invalid,
        );
        expect(
          parseError(_validBundle(panelToken: 'bad')),
          PairingErrorCode.invalid,
        );
        expect(
          parseError(_validBundle(links: 'vless://a')),
          PairingErrorCode.invalid,
        );
      },
    );

    test('enforces the 64 KiB boundary', () {
      final padded = _validBundle(name: 'a' * (pairingMaxFileBytes + 10));
      expect(
        () => parsePairingRequest(
          utf8.encode(json.encode(padded)),
          expectedId: _id,
          now: fixedNow,
        ),
        throwsA(
          isA<PairingInboxException>().having(
            (e) => e.code,
            'code',
            PairingErrorCode.invalid,
          ),
        ),
      );
    });
  });

  group('PairingInbox', () {
    test('creates missing directory, consumes request immediately, writes '
        'atomic result, and ignores temp/result files', () async {
      final nested = Directory(p.join(inboxDir.path, 'sub', 'pairing'));
      final handled = <PairingRequest>[];
      final inbox = PairingInbox(
        directory: nested,
        now: () => fixedNow,
        restrictPosixMode: false,
        onRequest: (request) async {
          expect(
            File(p.join(nested.path, '${request.id}.json')).existsSync(),
            isFalse,
          );
          handled.add(request);
          return (serverId: 'srv-1', importedLinks: request.links.length);
        },
      );
      addTearDown(inbox.close);

      await inbox.ensureDirectory();
      expect(nested.existsSync(), isTrue);

      File(p.join(nested.path, '$_id2.json.tmp')).writeAsStringSync('partial');
      final req = File(p.join(nested.path, '$_id.json'))
        ..writeAsStringSync(json.encode(_validBundle()));
      expect(req.existsSync(), isTrue);

      await inbox.scan();

      expect(handled, hasLength(1));
      expect(req.existsSync(), isFalse);
      expect(File(p.join(nested.path, '$_id2.json.tmp')).existsSync(), isTrue);
      final result =
          json.decode(
                File(
                  p.join(nested.path, '$_id.result.json'),
                ).readAsStringSync(),
              )
              as Map<String, Object?>;
      expect(result, {
        'version': 1,
        'id': _id,
        'ok': true,
        'serverId': 'srv-1',
        'importedLinks': 1,
      });
    });

    test(
      'removes abandoned temp and result files but keeps fresh ones',
      () async {
        final inbox = PairingInbox(
          directory: inboxDir,
          now: () => fixedNow,
          restrictPosixMode: false,
          onRequest: (request) async => (serverId: 'srv-1', importedLinks: 0),
        );
        addTearDown(inbox.close);
        final old = DateTime.now().subtract(const Duration(minutes: 11));
        final abandonedTemp = File(p.join(inboxDir.path, '$_id.json.tmp'))
          ..writeAsStringSync('{"ssh":{"privateKey":"x"}}')
          ..setLastModifiedSync(old);
        final abandonedResult = File(p.join(inboxDir.path, '$_id.result.json'))
          ..writeAsStringSync('{}')
          ..setLastModifiedSync(old);
        final freshTemp = File(p.join(inboxDir.path, '$_id2.json.tmp'))
          ..writeAsStringSync('partial')
          ..setLastModifiedSync(
            DateTime.now().subtract(const Duration(minutes: 1)),
          );
        final unrelated = File(p.join(inboxDir.path, 'notes.txt'))
          ..writeAsStringSync('keep')
          ..setLastModifiedSync(old);

        await inbox.scan();

        expect(abandonedTemp.existsSync(), isFalse);
        expect(abandonedResult.existsSync(), isFalse);
        expect(freshTemp.existsSync(), isTrue);
        expect(unrelated.existsSync(), isTrue);
      },
    );

    test(
      'processes files dropped while watching, serializing concurrent scans',
      () async {
        final done = Completer<void>();
        var calls = 0;
        final inbox = PairingInbox(
          directory: inboxDir,
          now: () => fixedNow,
          restrictPosixMode: false,
          onRequest: (request) async {
            calls++;
            if (!done.isCompleted) {
              done.complete();
            }
            return (serverId: 'srv-watch', importedLinks: 0);
          },
        );
        addTearDown(inbox.close);

        await inbox.start();
        writeRequest(_id, json.encode(_validBundle(links: const [])));
        await Future.wait([inbox.scan(), inbox.scan()]);
        await done.future.timeout(const Duration(seconds: 5));

        expect(calls, 1);
        final result = readResult(_id);
        expect(result['ok'], isTrue);
        expect(result['serverId'], 'srv-watch');
      },
    );

    test(
      'deletes oversized, directory and symlink requests with invalid error',
      () async {
        final inbox = PairingInbox(
          directory: inboxDir,
          now: () => fixedNow,
          restrictPosixMode: false,
          onRequest: (_) => fail('must reject before calling handler'),
        );
        addTearDown(inbox.close);

        File(
          p.join(inboxDir.path, '$_id.json'),
        ).writeAsBytesSync(List<int>.filled(pairingMaxFileBytes + 1, 65));
        Directory(p.join(inboxDir.path, '$_id2.json')).createSync();

        await inbox.scan();

        expect(File(p.join(inboxDir.path, '$_id.json')).existsSync(), isFalse);
        expect(
          Directory(p.join(inboxDir.path, '$_id2.json')).existsSync(),
          isFalse,
        );
        expect((readResult(_id)['error'] as Map)['code'], 'invalid');
        expect((readResult(_id2)['error'] as Map)['code'], 'invalid');

        final target = File(p.join(inboxDir.path, 'secret.txt'))
          ..writeAsStringSync(json.encode(_validBundle()));
        const id3 = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
        final link = Link(p.join(inboxDir.path, '$id3.json'));
        var createdLink = false;
        try {
          link.createSync(target.path);
          createdLink = true;
        } on FileSystemException {
          createdLink = false;
        }
        if (createdLink) {
          await inbox.scan();
          expect(link.existsSync(), isFalse);
          expect(target.existsSync(), isTrue);
          expect((readResult(id3)['error'] as Map)['code'], 'invalid');
        }
      },
    );

    test(
      'maps ssh, panel, store and import failures to contract error codes',
      () async {
        final cases = <(Exception, String)>[
          (const PanelSshException(PanelSshIssue.hostKeyMismatch), 'ssh'),
          (const PanelException(status: 401, code: 'unauthorized'), 'panel'),
          (const SecretStoreException('write', 1), 'store'),
          (
            const PairingInboxException(PairingErrorCode.import, 'bad link'),
            'import',
          ),
        ];
        for (final (error, expectedCode) in cases) {
          final inbox = PairingInbox(
            directory: inboxDir,
            now: () => fixedNow,
            restrictPosixMode: false,
            onRequest: (_) async => throw error,
          );
          writeRequest(_id, json.encode(_validBundle()));
          await inbox.scan();
          final result = readResult(_id);
          expect(result['ok'], isFalse);
          expect((result['error'] as Map)['code'], expectedCode);
          await inbox.close();
        }
      },
    );
  });
}

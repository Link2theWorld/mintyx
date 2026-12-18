import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:fl_clash/common/panel.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/common/panel_ssh.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_panel.dart';

class _LoopbackChannel implements SSHSocket {
  _LoopbackChannel(this._onWrite);

  final Future<void> Function(
    Uint8List request,
    StreamController<Uint8List> response,
  )
  _onWrite;
  final _incoming = StreamController<Uint8List>();
  final _outgoing = StreamController<List<int>>();
  final _done = Completer<void>();
  var _closed = false;

  void _init() {
    _outgoing.stream.listen((chunk) async {
      final bytes = chunk is Uint8List ? chunk : Uint8List.fromList(chunk);
      await _onWrite(bytes, _incoming);
    });
  }

  static _LoopbackChannel create(
    Future<void> Function(Uint8List request, StreamController<Uint8List> out)
    onWrite,
  ) => _LoopbackChannel(onWrite).._init();

  @override
  Stream<Uint8List> get stream => _incoming.stream;

  @override
  StreamSink<List<int>> get sink => _outgoing.sink;

  @override
  Future<void> get done => _done.future;

  @override
  Future<void> close() async {
    if (_closed) {
      return;
    }
    _closed = true;
    await _outgoing.close();
    if (!_incoming.isClosed) {
      await _incoming.close();
    }
    if (!_done.isCompleted) {
      _done.complete();
    }
  }

  @override
  void destroy() {
    unawaited(close());
  }

  @override
  Future<void> flush() async {
    // dart:io's Socket.flush locks the sink, so a channel write racing it throws.
    throw StateError('StreamSink is bound to a stream');
  }
}

class _FakeSshClient implements PanelSshClientHandle {
  _FakeSshClient({
    required this.onForward,
    this.authError,
    this.failFirstForward = false,
  });

  final Future<SSHSocket> Function(String host, int port) onForward;
  final Object? authError;
  final bool failFirstForward;
  final _done = Completer<void>();
  var _closed = false;
  var disconnected = false;
  var forwardCalls = 0;

  @override
  Future<void> get authenticated =>
      authError == null ? Future<void>.value() : Future<void>.error(authError!);

  @override
  Future<void> get done => _done.future;

  @override
  bool get isClosed => _closed;

  @override
  Future<SSHSocket> forwardLocal(String remoteHost, int remotePort) async {
    forwardCalls++;
    if (failFirstForward && forwardCalls == 1) {
      throw const SocketException('Connection dropped');
    }
    return onForward(remoteHost, remotePort);
  }

  @override
  Future<void> close() async {
    _closed = true;
    if (!_done.isCompleted) {
      _done.complete();
    }
  }

  @override
  Future<void> disconnect() async {
    disconnected = true;
    await close();
  }
}

void main() {
  group('parsePanelSshPrivateKey', () {
    test('parses an unencrypted OpenSSH ed25519 private key', () {
      final key = parsePanelSshPrivateKey(fakeSshPrivateKey);
      expect(key.name, 'ssh-ed25519');
    });

    test('rejects encrypted, non-ed25519 and malformed keys', () {
      final encrypted = fakeEd25519Key().pair.toPem(passphrase: 'secret');
      for (final bad in [
        '',
        'not a key',
        encrypted,
        '-----BEGIN RSA PRIVATE KEY-----\nAAAA\n-----END RSA PRIVATE KEY-----',
      ]) {
        expect(
          () => parsePanelSshPrivateKey(bad),
          throwsA(
            isA<PanelSshException>().having(
              (e) => e.issue,
              'issue',
              PanelSshIssue.invalidKey,
            ),
          ),
        );
      }
    });
  });

  group('SshHttpClientAdapter', () {
    test(
      'speaks HTTP/1.1 over direct-tcpip for JSON, chunked, 204 and IPv6',
      () async {
        final seenRequests = <String>[];
        final seenTargets = <(String, int)>[];
        final adapter = SshHttpClientAdapter(
          panelAddress: PanelAddress.tryParse('[::1]:8088')!,
          serverHost: '2001:db8::7',
          channelOpener: (host, port) async {
            seenTargets.add((host, port));
            return _LoopbackChannel.create((request, out) async {
              final text = utf8.decode(request);
              seenRequests.add(text);
              if (text.startsWith('GET /api/status ')) {
                const body =
                    '{"lineCount":3,"clientCount":2,"activeClientCount":1,'
                    '"totalUp":10,"totalDown":20}';
                out.add(
                  Uint8List.fromList(
                    utf8.encode(
                      'HTTP/1.1 100 Continue\r\n\r\n'
                      'HTTP/1.1 200 OK\r\n'
                      'Content-Type: application/json\r\n'
                      'Content-Length: ${body.length}\r\n\r\n'
                      '$body',
                    ),
                  ),
                );
              } else if (text.startsWith('GET /api/lines ')) {
                const part1 = '{"lines":[{"id":1,"name":"Tokyo",';
                const part2 = '"protocol":"vless","port":443,"enabled":true}]}';
                out.add(
                  Uint8List.fromList(
                    utf8.encode(
                      'HTTP/1.1 200 OK\r\n'
                      'Content-Type: application/json\r\n'
                      'Transfer-Encoding: chunked\r\n\r\n'
                      '${part1.length.toRadixString(16)};ext=1\r\n$part1\r\n'
                      '${part2.length.toRadixString(16)}\r\n$part2\r\n'
                      '0\r\n\r\n',
                    ),
                  ),
                );
              } else if (text.startsWith('POST /api/lines/1/disable ')) {
                out.add(
                  Uint8List.fromList(
                    utf8.encode('HTTP/1.1 204 No Content\r\n\r\n'),
                  ),
                );
              } else if (text.startsWith('GET /sub/tok?format=myntra ')) {
                out.add(
                  Uint8List.fromList(
                    utf8.encode(
                      'HTTP/1.1 200 OK\r\n'
                      'Subscription-Userinfo: upload=1; download=2; total=10\r\n\r\n'
                      'proxies: []\n',
                    ),
                  ),
                );
              }
              await out.close();
            });
          },
        );
        final api = PanelApi.ssh(
          host: '203.0.113.7',
          port: 22,
          user: 'mintyx-link',
          hostKey: fakeSshHostKey,
          privateKey: fakeSshPrivateKey,
          panelAddress: '[::1]:8088',
          token: fakePanelToken,
          findProxy: (_) => 'DIRECT',
          adapter: adapter,
        );

        final status = await api.status();
        expect(status.lineCount, 3);
        expect(seenTargets.first, ('::1', 8088));
        expect(seenRequests.first, contains('Host: [2001:db8::7]:8088\r\n'));
        expect(
          seenRequests.first,
          contains('authorization: Bearer $fakePanelToken\r\n'),
        );

        final lines = await api.lines();
        expect(lines.single.name, 'Tokyo');

        await api.setLineEnabled(1, false);

        final sub = await api.fetchSubscription('sub/tok?format=myntra');
        expect(utf8.decode(sub.bytes), 'proxies: []\n');
        expect(sub.subscriptionUserInfo, 'upload=1; download=2; total=10');
        expect(
          seenRequests.last.toLowerCase(),
          isNot(contains('authorization:')),
        );
      },
    );
  });

  group('connectSshSocket', () {
    test('routes through HTTP CONNECT proxy with Basic auth and keeps '
        'coalesced peer bytes', () async {
      final received = <String>[];
      final proxy = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(proxy.close);
      proxy.listen((socket) {
        socket.listen((chunk) {
          received.add(utf8.decode(chunk));
          socket.add(
            utf8.encode(
              'HTTP/1.1 200 Connection established\r\n\r\nSSH-2.0-Test\r\n',
            ),
          );
        });
      });

      final sshSocket = await connectSshSocket(
        '203.0.113.7',
        22,
        findProxy: (_) => 'PROXY alice:secret@127.0.0.1:${proxy.port}',
      );
      addTearDown(sshSocket.close);

      final firstChunk = await sshSocket.stream.first;
      expect(utf8.decode(firstChunk), 'SSH-2.0-Test\r\n');
      expect(received.single, contains('CONNECT 203.0.113.7:22 HTTP/1.1\r\n'));
      expect(
        received.single,
        contains(
          'Proxy-Authorization: Basic ${base64.encode(utf8.encode('alice:secret'))}\r\n',
        ),
      );
    });

    test('fails with PanelSshException when proxy rejects CONNECT', () async {
      final proxy = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(proxy.close);
      proxy.listen((socket) {
        socket.listen((_) {
          socket.add(utf8.encode('HTTP/1.1 407 Auth Required\r\n\r\n'));
        });
      });

      await expectLater(
        connectSshSocket(
          '203.0.113.7',
          22,
          findProxy: (_) => 'PROXY 127.0.0.1:${proxy.port}',
        ),
        throwsA(
          isA<PanelSshException>().having(
            (e) => e.issue,
            'issue',
            PanelSshIssue.connection,
          ),
        ),
      );
    });

    test('connects directly when findProxy returns DIRECT', () async {
      final target = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(target.close);
      target.listen((socket) {
        socket.add(utf8.encode('SSH-2.0-Direct\r\n'));
      });

      final sshSocket = await connectSshSocket(
        '127.0.0.1',
        target.port,
        findProxy: (_) => 'DIRECT',
      );
      addTearDown(sshSocket.close);

      expect(utf8.decode(await sshSocket.stream.first), 'SSH-2.0-Direct\r\n');
    });
  });

  group('PanelSshSession', () {
    test('reuses one connection, closes when idle, and reconnects once on '
        'stale channel failure', () async {
      final clients = <_FakeSshClient>[];
      var nextFailsForward = false;
      final session = PanelSshSession(
        host: '203.0.113.7',
        port: 22,
        user: 'mintyx-link',
        hostKey: fakeSshHostKey,
        privateKey: fakeSshPrivateKey,
        findProxy: (_) => 'DIRECT',
        idleTimeout: const Duration(milliseconds: 80),
        clientConnector:
            ({
              required host,
              required port,
              required user,
              required pinned,
              required keyPair,
              required connectTimeout,
            }) async {
              final client = _FakeSshClient(
                failFirstForward: nextFailsForward,
                onForward: (_, _) async =>
                    _LoopbackChannel.create((_, out) async {
                      out.add(Uint8List.fromList(utf8.encode('ok')));
                      await out.close();
                    }),
              );
              nextFailsForward = false;
              clients.add(client);
              return client;
            },
      );
      addTearDown(session.close);

      final results = await Future.wait([
        session.withChannel('127.0.0.1', 8088, (ch, _) async {
          ch.sink.add(const [1]);
          return utf8.decode(await ch.stream.first);
        }),
        session.withChannel('127.0.0.1', 8088, (ch, _) async {
          ch.sink.add(const [2]);
          return utf8.decode(await ch.stream.first);
        }),
      ]);
      expect(results, ['ok', 'ok']);
      expect(clients, hasLength(1));

      await Future<void>.delayed(const Duration(milliseconds: 140));
      expect(clients.single.disconnected, isTrue);
      expect(session.isConnected, isFalse);

      nextFailsForward = false;
      await session.withChannel('127.0.0.1', 8088, (ch, _) async {
        ch.sink.add(const [3]);
        await ch.stream.first;
      });
      expect(clients, hasLength(2));

      final staleClient = _FakeSshClient(
        failFirstForward: true,
        onForward: (_, _) async => _LoopbackChannel.create((_, out) async {
          await out.close();
        }),
      );
      expect(staleClient.isClosed, isFalse);

      final secondSession = PanelSshSession(
        host: '203.0.113.7',
        port: 22,
        user: 'mintyx-link',
        hostKey: fakeSshHostKey,
        privateKey: fakeSshPrivateKey,
        findProxy: (_) => 'DIRECT',
        clientConnector:
            ({
              required host,
              required port,
              required user,
              required pinned,
              required keyPair,
              required connectTimeout,
            }) async {
              final index = clients.length;
              final client = _FakeSshClient(
                onForward: (_, _) async {
                  if (index == 2 && clients[index].forwardCalls == 2) {
                    throw const SocketException('Broken pipe');
                  }
                  return _LoopbackChannel.create((_, out) async {
                    out.add(Uint8List.fromList(utf8.encode('recovered')));
                    await out.close();
                  });
                },
              );
              clients.add(client);
              return client;
            },
      );
      addTearDown(secondSession.close);

      await secondSession.withChannel('127.0.0.1', 8088, (ch, _) async {
        ch.sink.add(const [1]);
        await ch.stream.first;
      });
      final recovered = await secondSession.withChannel('127.0.0.1', 8088, (
        ch,
        _,
      ) async {
        ch.sink.add(const [2]);
        return utf8.decode(await ch.stream.first);
      });
      expect(recovered, 'recovered');
      expect(clients, hasLength(4));
    });

    test('treats host key mismatch and auth failure as hard errors', () async {
      for (final (sshError, expected) in [
        (SSHHostkeyError('mismatch'), PanelSshIssue.hostKeyMismatch),
        (SSHAuthFailError('rejected'), PanelSshIssue.authFailed),
      ]) {
        var attempts = 0;
        final session = PanelSshSession(
          host: '203.0.113.7',
          port: 22,
          user: 'mintyx-link',
          hostKey: fakeSshHostKey,
          privateKey: fakeSshPrivateKey,
          findProxy: (_) => 'DIRECT',
          clientConnector:
              ({
                required host,
                required port,
                required user,
                required pinned,
                required keyPair,
                required connectTimeout,
              }) async {
                attempts++;
                return _FakeSshClient(
                  authError: sshError,
                  onForward: (_, _) => fail('should not forward'),
                );
              },
        );
        addTearDown(session.close);

        await expectLater(
          session.withChannel('127.0.0.1', 8088, (_, _) async => null),
          throwsA(
            isA<PanelSshException>().having((e) => e.issue, 'issue', expected),
          ),
        );
        expect(attempts, 1);
      }
    });

    test(
      'opens a 127.0.0.1 browser forward and closes it on exit cleanup',
      () async {
        final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => upstream.close(force: true));
        upstream.listen((req) {
          req.response
            ..statusCode = 200
            ..write('mintyx-ui');
          unawaited(req.response.close());
        });

        final session = PanelSshSession(
          host: '203.0.113.7',
          port: 22,
          user: 'mintyx-link',
          hostKey: fakeSshHostKey,
          privateKey: fakeSshPrivateKey,
          findProxy: (_) => 'DIRECT',
          clientConnector:
              ({
                required host,
                required port,
                required user,
                required pinned,
                required keyPair,
                required connectTimeout,
              }) async => _FakeSshClient(
                onForward: (remoteHost, remotePort) =>
                    SSHSocket.connect(remoteHost, remotePort),
              ),
        );
        addTearDown(session.close);

        final uri = await session.openBrowserForward(
          PanelAddress(host: '127.0.0.1', port: upstream.port),
        );
        expect(uri.host, '127.0.0.1');

        // A widget test that ran earlier in the same isolate leaves the
        // binding's mock HttpClient behind, which answers 400 with no body.
        final bindingOverrides = HttpOverrides.current;
        HttpOverrides.global = null;
        addTearDown(() => HttpOverrides.global = bindingOverrides);
        final http = HttpClient();
        addTearDown(http.close);
        final req = await http.getUrl(uri);
        final res = await req.close();
        expect(await utf8.decoder.bind(res).join(), 'mintyx-ui');

        await closeAllPanelBrowserForwards();

        await expectLater(
          Socket.connect('127.0.0.1', uri.port),
          throwsA(isA<SocketException>()),
        );
      },
    );
  });
}

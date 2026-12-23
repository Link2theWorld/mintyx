import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:dio/dio.dart';
import 'package:fl_clash/common/app_localizations.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/common/panel_ssh.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' show basename, join;

import '../helpers/fake_panel.dart';

const _mib = 1 << 20;

Map<String, Object> _refusal(String code, [String field = '']) => {
  'error': {'code': code, 'message': '', 'field': field},
};

/// The file routes of a panel on a real socket, which is where a transfer
/// breaks.
class _FilePanel {
  _FilePanel._(this._server) {
    _server.listen(_answer, onError: (Object _) {});
  }

  static Future<_FilePanel> start() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    return _FilePanel._(server);
  }

  final HttpServer _server;
  final names = <String>['旧文件.txt'];
  final requests = <({String call, HttpHeaders headers, Uri uri})>[];
  var stored = 0;
  var diskFree = 100 * _mib;

  /// What the panel answers a text file sent to it, given its body.
  (int, Object) Function(Map<String, Object?> body) save = (body) =>
      body['revision'] == '-'
      ? (HttpStatus.notFound, _refusal('not_found'))
      : (HttpStatus.ok, {'revision': 'r1'});

  int get port => _server.port;

  Future<void> Function(HttpRequest request) download = (request) async {};

  late Future<void> Function(HttpRequest request) upload = (request) async {
    await for (final chunk in request) {
      stored += chunk.length;
    }
    request.response.statusCode = HttpStatus.created;
    await request.response.close();
  };

  List<String> get calls => [for (final request in requests) request.call];

  Future<void> _json(HttpRequest request, Object body, [int status = 200]) {
    request.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..write(json.encode(body));
    return request.response.close();
  }

  Future<void> refuse(HttpRequest request, int status, String field) =>
      _json(request, _refusal('conflict', field), status);

  Future<void> _save(HttpRequest request) async {
    final body = await utf8.decodeStream(request);
    final (status, answer) = save(json.decode(body) as Map<String, Object?>);
    await _json(request, answer, status);
  }

  Future<void> _answer(HttpRequest request) async {
    final call = '${request.method} ${request.uri.path}';
    requests.add((call: call, headers: request.headers, uri: request.uri));
    try {
      await switch (call) {
        'GET /api/files' => _json(request, {
          'path': '/root',
          'entries': [
            for (final name in names) {'name': name},
          ],
          'free': diskFree,
        }),
        'GET /api/files/content' => download(request),
        'PUT /api/files/content' => upload(request),
        'PUT /api/files/text' => _save(request),
        _ => _json(request, <String, Object>{}),
      };
    } on IOException {
      return;
    }
  }
}

class _SshClient implements PanelSshClientHandle {
  _SshClient(this.connect);

  final Future<SSHSocket> Function(String host, int port) connect;
  final _done = Completer<void>();
  final _channels = <SSHSocket>[];

  @override
  Future<void> get authenticated async {}

  @override
  Future<void> get done => _done.future;

  @override
  bool get isClosed => _done.isCompleted;

  @override
  Future<SSHSocket> forwardLocal(String remoteHost, int remotePort) async {
    final channel = await connect(remoteHost, remotePort);
    _channels.add(channel);
    return channel;
  }

  @override
  Future<void> close() async {
    if (!_done.isCompleted) {
      _done.complete();
      for (final channel in _channels) {
        channel.destroy();
      }
    }
  }

  @override
  Future<void> disconnect() => close();
}

/// Takes the first bytes of an upload and then none, as a channel does while
/// the server has not granted it more room.
class _StuckChannel implements SSHSocket {
  _StuckChannel(this.answer) {
    _taking = _outgoing.stream.listen((chunk) {
      final request = latin1.decode(chunk, allowInvalid: true);
      if (request.startsWith('PUT /api/files/content')) {
        _taking.pause();
      } else {
        _incoming.add(answer(request));
      }
    }, onDone: _ended.complete);
  }

  final Uint8List Function(String request) answer;
  final _incoming = StreamController<Uint8List>();
  final _outgoing = StreamController<List<int>>();
  late final StreamSubscription<List<int>> _taking;
  final _ended = Completer<void>();

  /// Takes the rest and completes once no more is coming.
  Future<void> drain() {
    _taking
      ..onData((_) {})
      ..resume();
    return _ended.future;
  }

  @override
  Stream<Uint8List> get stream => _incoming.stream;

  @override
  StreamSink<List<int>> get sink => _outgoing.sink;

  @override
  Future<void> get done async {}

  @override
  Future<void> close() async => destroy();

  @override
  void destroy() {
    unawaited(_outgoing.close());
    unawaited(_incoming.close());
  }

  @override
  Future<void> flush() async {}
}

PanelApi _sshApi(
  int port,
  Future<SSHSocket> Function(String, int) connect, {
  List<_SshClient>? clients,
}) {
  final api = PanelApi.ssh(
    host: '203.0.113.7',
    port: 22,
    user: 'mintyx-link',
    hostKey: fakeSshHostKey,
    privateKey: fakeSshPrivateKey,
    panelAddress: '127.0.0.1:$port',
    token: 'mtx_token',
    findProxy: (_) => 'DIRECT',
    session: PanelSshSession(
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
            final client = _SshClient(connect);
            clients?.add(client);
            return client;
          },
    ),
  );
  addTearDown(api.close);
  return api;
}

void main() {
  late Directory folder;
  late _FilePanel panel;
  late PanelApi direct;

  setUp(() async {
    final bindingOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = bindingOverrides);
    folder = await Directory.systemTemp.createTemp('panel_transfer');
    addTearDown(() => folder.delete(recursive: true));
    panel = await _FilePanel.start();
    direct = PanelApi(
      url: 'http://127.0.0.1:${panel.port}',
      token: 'mtx_token',
      findProxy: (_) => 'DIRECT',
    );
    addTearDown(direct.close);
  });

  File local(String name) => File(join(folder.path, name));

  File sized(int bytes) =>
      local('source.bin')..writeAsBytesSync(Uint8List(bytes));

  List<String> left() => [
    for (final entry in folder.listSync()) basename(entry.path),
  ];

  Future<void> send(
    HttpRequest request,
    int bytes, {
    Future<void>? afterFirst,
  }) async {
    final response = request.response
      ..contentLength = bytes
      ..bufferOutput = false;
    for (var sent = 0; sent < bytes; sent += _mib) {
      response.add(Uint8List(_mib));
      await response.flush();
      if (sent == 0) await afterFirst;
    }
    await response.close();
  }

  Future<void> hangUp(HttpRequest request, {int promised = 0}) async {
    final socket = await request.response.detachSocket(writeHeaders: false);
    if (promised > 0) {
      socket
        ..write('HTTP/1.1 200 OK\r\nContent-Length: $promised\r\n\r\n')
        ..add(Uint8List(2 * _mib));
      await socket.flush();
    }
    socket.destroy();
  }

  Matcher said(String message) => throwsA(
    isA<DioException>().having(
      (e) =>
          userFacingErrorMessage(e, lookupAppLocalizations(const Locale('zh'))),
      'message',
      message,
    ),
  );

  final zh = lookupAppLocalizations(const Locale('zh'));

  for (final ssh in [false, true]) {
    group(ssh ? 'over SSH' : 'directly', () {
      late PanelApi api;

      setUp(() {
        api = ssh ? _sshApi(panel.port, SSHSocket.connect) : direct;
      });

      test('a download arrives whole and tells how far it is', () async {
        final underWay = Completer<void>();
        // The rest waits for the first news, however fast the machine is.
        panel.download = (request) =>
            send(request, 6 * _mib, afterFirst: underWay.future);
        final steps = <(int, int)>[];
        await api.downloadFile(
          '/root/照片.zip',
          local('照片.zip'),
          onProgress: (done, total) {
            steps.add((done, total));
            if (!underWay.isCompleted) underWay.complete();
          },
        );
        expect(local('照片.zip').lengthSync(), 6 * _mib);
        expect(steps.first.$1, lessThan(6 * _mib));
        expect(steps.last, (6 * _mib, 6 * _mib));
        expect(left(), ['照片.zip']);
        expect(panel.requests.last.uri.queryParameters, {
          'path': '/root/照片.zip',
        });
        expect(
          panel.requests.last.headers.value('authorization'),
          'Bearer mtx_token',
        );
      });

      test('a download nobody follows arrives too', () async {
        panel.download = (request) => send(request, 2 * _mib);
        await api.downloadFile('/root/照片.zip', local('照片.zip'));
        expect(local('照片.zip').lengthSync(), 2 * _mib);
      });

      test('a download cut short leaves no half file, and an older copy '
          'as it was', () async {
        panel.download = (request) => hangUp(request, promised: 6 * _mib);
        local('照片.zip').writeAsStringSync('older');
        await expectLater(
          api.downloadFile('/root/照片.zip', local('照片.zip')),
          said(zh.networkConnectionError),
        );
        expect(left(), ['照片.zip']);
        expect(local('照片.zip').readAsStringSync(), 'older');
      });

      test('a download called off stops and leaves nothing', () async {
        final cancel = PanelTransferCancel();
        final gone = Completer<void>();
        panel.download = (request) async {
          try {
            await send(request, 4096 * _mib);
          } finally {
            gone.complete();
          }
        };
        await expectLater(
          api.downloadFile(
            '/root/照片.zip',
            local('照片.zip'),
            onProgress: (done, _) => cancel.cancel(),
            cancel: cancel,
          ),
          said(zh.networkCancelledError),
        );
        expect(left(), isEmpty);
        await gone.future.timeout(const Duration(seconds: 20));
      });

      test('a transfer goes on when the panel is connected to anew', () async {
        // More than the system takes in ahead of the reader.
        panel.download = (request) => send(request, 60 * _mib);
        await api.downloadFile(
          '/root/照片.zip',
          local('照片.zip'),
          onProgress: (_, _) => api.close(),
        );
        expect(local('照片.zip').lengthSync(), 60 * _mib);
      });

      test('a refused download says why', () async {
        panel.download = (request) => panel.refuse(request, 409, 'state');
        await expectLater(
          api.downloadFile('/root/a', local('a')),
          throwsA(
            isA<PanelException>().having((e) => e.field, 'field', 'state'),
          ),
        );
        expect(left(), isEmpty);
      });

      test('an upload arrives whole and tells how far it is', () async {
        final steps = <(int, int)>[];
        await api.uploadFile(
          sized(6 * _mib),
          '/root/旅行.mp4',
          onProgress: (done, total) => steps.add((done, total)),
        );
        expect(panel.stored, 6 * _mib);
        expect(steps.last, (6 * _mib, 6 * _mib));
        final request = panel.requests.last;
        expect(request.headers.contentLength, 6 * _mib);
        expect(request.uri.queryParameters, {'path': '/root/旅行.mp4'});
      });

      test('an upload cut short says the connection broke', () async {
        panel.upload = (request) async {
          await request.first;
          await hangUp(request);
        };
        await expectLater(
          api.uploadFile(sized(40 * _mib), '/root/旅行.mp4'),
          said(zh.networkConnectionError),
        );
      });

      test('an upload called off stops at the panel too', () async {
        final cancel = PanelTransferCancel();
        final broken = Completer<void>();
        panel.upload = (request) async {
          try {
            await for (final chunk in request) {
              panel.stored += chunk.length;
            }
          } on Exception {
            broken.complete();
          }
        };
        await expectLater(
          api.uploadFile(
            sized(40 * _mib),
            '/root/旅行.mp4',
            onProgress: (_, _) {
              if (panel.stored > 0) {
                cancel.cancel();
              }
            },
            cancel: cancel,
          ),
          said(zh.networkCancelledError),
        );
        await broken.future.timeout(const Duration(seconds: 20));
        expect(panel.stored, lessThan(40 * _mib));
      });
    });
  }

  test('a taken name is told before a byte is sent, unless it is to be '
      'replaced', () async {
    await expectLater(
      direct.uploadFile(sized(_mib), '/root/旧文件.txt'),
      throwsA(isA<PanelException>().having((e) => e.field, 'field', 'exists')),
    );
    expect(panel.calls, ['GET /api/files']);
    await direct.uploadFile(sized(_mib), '/root/旧文件.txt', overwrite: true);
    expect(panel.requests.last.uri.queryParameters['overwrite'], '1');
  });

  test('a taken name past the end of a long list is told before a byte is '
      'sent', () async {
    panel.save = (_) => (HttpStatus.conflict, _refusal('conflict', 'revision'));
    await expectLater(
      direct.uploadFile(sized(_mib), '/root/列表外.txt'),
      throwsA(isA<PanelException>().having((e) => e.field, 'field', 'exists')),
    );
    expect(panel.calls, isNot(contains('PUT /api/files/content')));
    await direct.uploadFile(sized(_mib), '/root/列表外.txt', overwrite: true);
    expect(panel.stored, _mib);
  });

  test('an upload that filled the disk says so, though the refusal was lost '
      'with the connection', () async {
    panel.upload = (request) async {
      await request.first;
      panel.diskFree = 30 * _mib;
      await hangUp(request);
    };
    await expectLater(
      direct.uploadFile(sized(40 * _mib), '/root/旅行.mp4'),
      throwsA(isA<PanelException>().having((e) => e.field, 'field', 'space')),
    );
    expect(panel.calls, contains('PUT /api/files/content'));
  });

  test('a disk without the room says so before a byte is sent', () async {
    panel.diskFree = 30 * _mib;
    await expectLater(
      direct.uploadFile(sized(40 * _mib), '/root/旅行.mp4'),
      throwsA(isA<PanelException>().having((e) => e.field, 'field', 'space')),
    );
    expect(panel.calls, isNot(contains('PUT /api/files/content')));
  });

  test('a place that takes no files says so before a byte is sent', () async {
    panel.save = (_) => (HttpStatus.forbidden, _refusal('forbidden', 'path'));
    await expectLater(
      direct.uploadFile(sized(_mib), '/proc/旅行.mp4'),
      throwsA(isA<PanelException>().having((e) => e.field, 'field', 'path')),
    );
    expect(panel.calls, ['GET /api/files', 'PUT /api/files/text']);
  });

  test('an upload onto a read-only disk says so, though the refusal was lost '
      'with the connection', () async {
    panel
      ..save = (body) {
        return body['revision'] == '-'
            ? (HttpStatus.notFound, _refusal('not_found'))
            : (HttpStatus.forbidden, _refusal('forbidden', 'denied'));
      }
      ..upload = (request) async {
        await request.first;
        await hangUp(request);
      };
    await expectLater(
      direct.uploadFile(sized(40 * _mib), '/root/旅行.mp4'),
      throwsA(isA<PanelException>().having((e) => e.field, 'field', 'denied')),
    );
    expect(panel.calls, isNot(contains('DELETE /api/files')));
  });

  test('a broken upload leaves nothing behind from finding out why', () async {
    final saved = <Object?>[];
    panel
      ..save = (body) {
        if (body['revision'] == '-') {
          return (HttpStatus.notFound, _refusal('not_found'));
        }
        saved.add(body['path']);
        return (HttpStatus.ok, {'revision': 'r1'});
      }
      ..upload = (request) async {
        await request.first;
        await hangUp(request);
      };
    await expectLater(
      direct.uploadFile(sized(40 * _mib), '/root/旅行.mp4'),
      said(zh.networkConnectionError),
    );
    expect(panel.calls.last, 'DELETE /api/files');
    expect(saved, [panel.requests.last.uri.queryParameters['path']]);
  });

  test('a local file that is gone, and a folder that is not there', () async {
    Matcher local_(PanelLocalFileIssue issue) => throwsA(
      isA<PanelLocalFileException>().having((e) => e.issue, 'issue', issue),
    );
    await expectLater(
      direct.uploadFile(local('missing'), '/root/a'),
      local_(PanelLocalFileIssue.read),
    );
    panel.download = (request) => send(request, _mib);
    await expectLater(
      direct.downloadFile('/root/a', local(join('nowhere', 'a'))),
      local_(PanelLocalFileIssue.write),
    );
  });

  test('a file goes over an SSH connection of its own, so that what is asked '
      'meanwhile neither waits for it nor breaks it off', () async {
    final clients = <_SshClient>[];
    final api = _sshApi(panel.port, SSHSocket.connect, clients: clients);
    final arrived = Completer<void>();
    final answer = Completer<void>();
    panel.upload = (request) async {
      await request.drain<void>();
      arrived.complete();
      await answer.future;
      request.response.statusCode = HttpStatus.created;
      await request.response.close();
    };
    final upload = api.uploadFile(sized(_mib), '/root/旅行.mp4');
    await arrived.future;
    expect(clients, hasLength(2));
    await api.folder('/root');
    expect([for (final client in clients) client.isClosed], [false, false]);
    answer.complete();
    await upload;
    expect([for (final client in clients) client.isClosed], [false, true]);
  });

  test('an upload waits for the SSH channel instead of piling up', () async {
    final channels = <_StuckChannel>[];
    final api = _sshApi(8088, (_, _) async {
      final channel = _StuckChannel((_) {
        final body = json.encode({'path': '/root', 'entries': <Object>[]});
        return utf8.encode(
          'HTTP/1.1 200 OK\r\nContent-Type: application/json\r\n'
          'Content-Length: ${body.length}\r\n\r\n$body',
        );
      });
      channels.add(channel);
      return channel;
    });
    final cancel = PanelTransferCancel();
    var sent = 0;
    final upload = api.uploadFile(
      sized(200 * _mib),
      '/root/旅行.mp4',
      onProgress: (done, _) => sent = done,
      cancel: cancel,
    );
    final stopped = expectLater(upload, said(zh.networkCancelledError));
    var before = -1;
    while (before != sent || sent == 0) {
      before = sent;
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
    expect(sent, lessThan(40 * _mib));
    cancel.cancel();
    await stopped;
    await channels.last.drain().timeout(const Duration(seconds: 20));
  });
}

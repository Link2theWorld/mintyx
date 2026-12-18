import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:dio/dio.dart';
import 'package:fl_clash/common/panel.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/common/panel_ssh.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel_account.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_panel.dart';

const _url = 'https://panel.example.com/mintyx';
const _cookie = 'mintyx_session=s3cr3t';
const _session = PanelSession(username: 'admin', cookie: 's3cr3t');

typedef _Reply = ({int status, Object? body, List<String> cookies});

_Reply _ok(Object? body, {int status = 200, List<String> cookies = const []}) =>
    (status: status, body: body, cookies: cookies);

_Reply _error(int status, String code, {String field = ''}) => (
  status: status,
  body: {
    'error': {'code': code, 'message': '', 'field': field},
  },
  cookies: const [],
);

class _Request {
  _Request(this.method, this.path, this.headers, this.body);

  final String method;
  final String path;
  final Map<String, dynamic> headers;
  final Object? body;

  Object? header(String name) => headers.entries
      .where((entry) => entry.key.toLowerCase() == name)
      .map((entry) => entry.value)
      .firstOrNull;
}

class _Adapter implements HttpClientAdapter {
  _Adapter(this.replies);

  final Map<String, _Reply> replies;
  final requests = <_Request>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final bytes = requestStream == null
        ? null
        : await requestStream.expand((chunk) => chunk).toList();
    requests.add(
      _Request(
        options.method,
        options.uri.path,
        options.headers,
        bytes == null ? null : json.decode(utf8.decode(bytes)),
      ),
    );
    final reply =
        replies['${options.method} ${options.uri.path}'] ??
        _error(404, 'not_found');
    final body = reply.body;
    return ResponseBody.fromString(
      body == null ? '' : json.encode(body),
      reply.status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
        if (reply.cookies.isNotEmpty) 'set-cookie': reply.cookies,
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

PanelApi _api(_Adapter adapter) => PanelApi(
  url: _url,
  token: fakePanelToken,
  findProxy: (_) => 'DIRECT',
  adapter: adapter,
);

class _LoopbackChannel implements SSHSocket {
  _LoopbackChannel(this._onWrite) {
    _outgoing.stream.listen((chunk) async {
      await _onWrite(Uint8List.fromList(chunk), _incoming);
    });
  }

  final Future<void> Function(Uint8List request, StreamController<Uint8List>)
  _onWrite;
  final _incoming = StreamController<Uint8List>();
  final _outgoing = StreamController<List<int>>();
  final _done = Completer<void>();

  @override
  Stream<Uint8List> get stream => _incoming.stream;

  @override
  StreamSink<List<int>> get sink => _outgoing.sink;

  @override
  Future<void> get done => _done.future;

  @override
  Future<void> close() async {
    await _outgoing.close();
    if (!_incoming.isClosed) {
      await _incoming.close();
    }
    if (!_done.isCompleted) {
      _done.complete();
    }
  }

  @override
  void destroy() => unawaited(close());

  @override
  Future<void> flush() async {}
}

void main() {
  test('signs in with the panel cookie, never the bearer token', () async {
    final adapter = _Adapter({
      'POST /mintyx/api/login': _ok(
        null,
        status: 204,
        cookies: [
          'theme=dark; Path=/',
          '$_cookie; Path=/mintyx; HttpOnly; SameSite=Strict',
        ],
      ),
    });

    final login = await _api(adapter).login('admin', 'correct horse');

    expect(login, isA<PanelSignedIn>());
    expect((login as PanelSignedIn).session, _session);
    final request = adapter.requests.single;
    expect(request.method, 'POST');
    expect(request.body, {'username': 'admin', 'password': 'correct horse'});
    expect(request.header('authorization'), isNull);
    expect(request.header('x-mintyx'), '1');
    expect(request.header('cookie'), isNull);
    expect(request.header('origin'), isNull);
  });

  test('a sign-in answered without the session cookie is no panel', () async {
    final adapter = _Adapter({
      'POST /mintyx/api/login': _ok(
        null,
        status: 204,
        cookies: ['mintyx_session=; Path=/', 'other=1'],
      ),
    });

    expect(
      _api(adapter).login('admin', 'correct horse'),
      throwsA(isA<PanelException>().having((e) => e.isNotPanel, 'not', true)),
    );
  });

  test('two-step sign-in answers a challenge that a code redeems', () async {
    final adapter = _Adapter({
      'POST /mintyx/api/login': _ok({
        'totpRequired': true,
        'challenge': 'ch-1',
      }),
      'POST /mintyx/api/login/totp': _ok(
        null,
        status: 204,
        cookies: ['$_cookie; Path=/mintyx'],
      ),
    });
    final api = _api(adapter);

    final login = await api.login('admin', 'correct horse');
    expect(login, isA<PanelTotpRequired>());
    final challenge = (login as PanelTotpRequired).challenge;
    expect(challenge, 'ch-1');

    final session = await api.loginTotp(
      'admin',
      challenge: challenge,
      code: '123456',
    );
    expect(session, _session);
    final redeem = adapter.requests.last;
    expect(redeem.path, '/mintyx/api/login/totp');
    expect(redeem.body, {'challenge': 'ch-1', 'code': '123456'});
    expect(redeem.header('authorization'), isNull);
    expect(redeem.header('x-mintyx'), '1');
  });

  test('a wrong code is a refusal, not an ended session', () async {
    final adapter = _Adapter({
      'POST /mintyx/api/login/totp': _error(401, 'unauthorized', field: 'code'),
    });

    expect(
      _api(adapter).loginTotp('admin', challenge: 'ch-1', code: '000000'),
      throwsA(
        isA<PanelException>()
            .having((e) => e.status, 'status', 401)
            .having((e) => e.field, 'field', 'code'),
      ),
    );
  });

  test('an expired challenge is a refusal that names the challenge', () async {
    final adapter = _Adapter({
      'POST /mintyx/api/login/totp': _error(
        401,
        'unauthorized',
        field: 'challenge',
      ),
    });

    expect(
      _api(adapter).loginTotp('admin', challenge: 'ch-1', code: '123456'),
      throwsA(
        isA<PanelException>()
            .having((e) => e.status, 'status', 401)
            .having((e) => e.field, 'field', 'challenge'),
      ),
    );
  });

  test(
    'session calls carry the cookie, and X-Mintyx on changes only',
    () async {
      final adapter = _Adapter({
        'GET /mintyx/api/totp': _ok({'enabled': false}),
        'POST /mintyx/api/totp/setup': _ok({
          'secret': 'JBSWY3DPEHPK3PXP',
          'uri': 'otpauth://totp/Mintyx:admin?secret=JBSWY3DPEHPK3PXP',
        }),
        'POST /mintyx/api/totp/enable': _ok(null, status: 204),
        'POST /mintyx/api/totp/disable': _ok(null, status: 204),
        'PUT /mintyx/api/password': _ok(null, status: 204),
        'GET /mintyx/api/tokens': _ok([
          {
            'id': 3,
            'name': 'Myntra',
            'scope': 'write',
            'createdAt': '2026-12-01T08:00:00Z',
            'lastUsedAt': '2026-12-06T09:30:00Z',
          },
        ]),
        'POST /mintyx/api/tokens': _ok({
          'id': 4,
          'name': 'laptop',
          'scope': 'read',
          'createdAt': '2026-12-07T08:00:00Z',
          'lastUsedAt': null,
          'token': 'mtx_NewTokenShownOnlyOnce0000',
        }, status: 201),
        'DELETE /mintyx/api/tokens/3': _ok(null, status: 204),
        'POST /mintyx/api/logout': _ok(null, status: 204),
      });
      final api = _api(adapter);

      expect(await api.totpEnabled(_session), isFalse);
      final setup = await api.setupTotp(_session);
      expect(setup.secret, 'JBSWY3DPEHPK3PXP');
      expect(setup.uri, startsWith('otpauth://totp/'));
      await api.enableTotp(_session, password: 'pw', code: '123456');
      await api.disableTotp(_session, password: 'pw', code: '654321');
      await api.changePassword(_session, current: 'old', next: 'new password');
      final tokens = await api.tokens(_session);
      expect(tokens.single.name, 'Myntra');
      expect(tokens.single.scope, PanelTokenScope.write);
      expect(tokens.single.lastUsedAt, DateTime.utc(2026, 12, 6, 9, 30));
      final created = await api.createToken(
        _session,
        name: 'laptop',
        scope: PanelTokenScope.read,
        password: 'pw',
      );
      expect(created.token.id, 4);
      expect(created.secret, 'mtx_NewTokenShownOnlyOnce0000');
      expect(created.toString(), isNot(contains(created.secret)));
      await api.deleteToken(_session, 3);
      await api.logout(_session);

      for (final request in adapter.requests) {
        final reason = '${request.method} ${request.path}';
        expect(request.header('authorization'), isNull, reason: reason);
        expect(request.header('cookie'), _cookie, reason: reason);
        expect(request.header('origin'), isNull, reason: reason);
        expect(
          request.header('x-mintyx'),
          request.method == 'GET' ? isNull : '1',
          reason: reason,
        );
      }
      final bodies = {
        for (final request in adapter.requests)
          '${request.method} ${request.path}': request.body,
      };
      expect(bodies['PUT /mintyx/api/password'], {
        'current': 'old',
        'new': 'new password',
      });
      expect(bodies['POST /mintyx/api/totp/enable'], {
        'password': 'pw',
        'code': '123456',
      });
      expect(bodies['POST /mintyx/api/totp/disable'], {
        'password': 'pw',
        'code': '654321',
      });
      expect(bodies['POST /mintyx/api/tokens'], {
        'name': 'laptop',
        'scope': 'read',
        'pairing': false,
        'password': 'pw',
      });
    },
  );

  test('a token made for pairing says so to the panel', () async {
    final adapter = _Adapter({
      'POST /mintyx/api/tokens': _ok({
        'id': 5,
        'name': 'Myntra',
        'scope': 'write',
        'token': 'mtx_PairingTokenShownOnlyOnce00',
      }, status: 201),
    });

    await _api(adapter).createToken(
      _session,
      name: 'Myntra',
      scope: 'write',
      password: 'pw',
      pairing: true,
    );

    expect(adapter.requests.single.body, {
      'name': 'Myntra',
      'scope': 'write',
      'pairing': true,
      'password': 'pw',
    });
  });

  test('a login key is added with the password', () async {
    final adapter = _Adapter({
      'POST /mintyx/api/login-keys': _ok({
        'id': 9,
        'name': 'Myntra · mac',
        'algorithm': 'p256',
        'hardware': true,
        'scope': 'write',
      }, status: 201),
    });

    final key = await _api(adapter).addLoginKey(_session, (
      name: 'Myntra · mac',
      hardware: true,
      scope: 'write',
      publicKey: 'BBBB',
    ), password: 'pw');

    expect(key.id, 9);
    expect(adapter.requests.single.body, {
      'name': 'Myntra · mac',
      'algorithm': 'p256',
      'hardware': true,
      'scope': 'write',
      'publicKey': 'BBBB',
      'password': 'pw',
    });
  });

  test('a 401 on a session call ends the session', () async {
    final adapter = _Adapter({
      'GET /mintyx/api/tokens': _error(401, 'unauthorized'),
      'POST /mintyx/api/tokens': _error(409, 'conflict', field: 'name'),
    });
    final api = _api(adapter);

    await expectLater(
      api.tokens(_session),
      throwsA(isA<PanelSessionEndedException>()),
    );
    await expectLater(
      api.createToken(_session, name: 'Myntra', scope: 'write', password: 'pw'),
      throwsA(
        isA<PanelException>()
            .having((e) => e.code, 'code', 'conflict')
            .having((e) => e.field, 'field', 'name'),
      ),
    );
  });

  test('reads the certificate fingerprint with the token', () async {
    final adapter = _Adapter({
      'GET /mintyx/api/tls': _ok({'fingerprint': fakePanelCertificate}),
    });

    expect(await _api(adapter).tlsFingerprint(), fakePanelCertificate);
    final request = adapter.requests.single;
    expect(request.header('authorization'), 'Bearer $fakePanelToken');
    expect(request.header('cookie'), isNull);

    adapter.replies['GET /mintyx/api/tls'] = _ok({'fingerprint': null});
    expect(await _api(adapter).tlsFingerprint(), isNull);
  });

  test('the session cookie comes back through the SSH tunnel', () async {
    final requests = <String>[];
    final adapter = SshHttpClientAdapter(
      panelAddress: PanelAddress.tryParse('127.0.0.1:8088')!,
      serverHost: '203.0.113.7',
      channelOpener: (_, _) async => _LoopbackChannel((request, out) async {
        final text = utf8.decode(request);
        requests.add(text.toLowerCase());
        out.add(
          Uint8List.fromList(
            utf8.encode(
              text.startsWith('POST /api/login ')
                  ? 'HTTP/1.1 204 No Content\r\n'
                        'Set-Cookie: other=1; Path=/\r\n'
                        'Set-Cookie: mintyx_session=tunnel; Path=/; HttpOnly\r\n'
                        '\r\n'
                  : 'HTTP/1.1 200 OK\r\n'
                        'Content-Type: application/json\r\n'
                        'Content-Length: 17\r\n\r\n'
                        '{"enabled":true}\n',
            ),
          ),
        );
        await out.close();
      }),
    );
    final api = PanelApi.ssh(
      host: '203.0.113.7',
      port: 22,
      user: 'mintyx-link',
      hostKey: fakeSshHostKey,
      privateKey: fakeSshPrivateKey,
      panelAddress: '127.0.0.1:8088',
      token: fakePanelToken,
      findProxy: (_) => 'DIRECT',
      adapter: adapter,
    );

    final login = await api.login('admin', 'correct horse');
    final session = (login as PanelSignedIn).session;
    expect(session.cookie, 'tunnel');
    expect(await api.totpEnabled(session), isTrue);

    expect(requests.first, isNot(contains('authorization:')));
    expect(requests.first, contains('x-mintyx: 1\r\n'));
    expect(requests.last, isNot(contains('authorization:')));
    expect(requests.last, isNot(contains('x-mintyx:')));
    expect(requests.last, contains('cookie: mintyx_session=tunnel\r\n'));
  });

  group('connection code', () {
    test('encodes each value as encodeURIComponent does', () {
      final code = panelConnectionCode(
        url: _url,
        token: fakePanelToken,
        name: 'Tokyo & Osaka',
        fingerprint: fakePanelCertificate,
      );

      expect(
        code,
        'myntra://panel?url=https%3A%2F%2Fpanel.example.com%2Fmintyx'
        '&token=$fakePanelToken&name=Tokyo%20%26%20Osaka'
        '&fp=$fakePanelCertificate',
      );
      final pairing = PanelPairing.parse(code);
      expect(pairing.url, _url);
      expect(pairing.token, fakePanelToken);
      expect(pairing.name, 'Tokyo & Osaka');
      expect(pairing.fingerprint, fakePanelCertificate);
    });

    test('leaves the fingerprint out when the panel gives none', () {
      final code = panelConnectionCode(
        url: _url,
        token: fakePanelToken,
        name: 'panel.example.com',
        fingerprint: null,
      );

      expect(code, isNot(contains('fp=')));
      expect(PanelPairing.parse(code).fingerprint, isEmpty);
    });

    test('numbers a token name that is taken', () {
      expect(panelFreeTokenName('Myntra', {}), 'Myntra');
      expect(panelFreeTokenName('Myntra', {'Myntra'}), 'Myntra 2');
      expect(
        panelFreeTokenName('Myntra', {'Myntra', 'Myntra 2', 'other'}),
        'Myntra 3',
      );
    });

    test('a code is six digits, spaces aside', () {
      expect(isPanelTotpCode('123 456'), isTrue);
      expect(panelTotpDigits(' 123 456 '), '123456');
      expect(isPanelTotpCode('12345'), isFalse);
      expect(isPanelTotpCode('12345a'), isFalse);
    });
  });
}

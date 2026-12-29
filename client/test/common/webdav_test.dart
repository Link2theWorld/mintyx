import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fl_clash/common/webdav.dart';
import 'package:flutter_test/flutter_test.dart';

class _ScriptedAdapter implements HttpClientAdapter {
  _ScriptedAdapter(this._responses);

  final ResponseBody Function(RequestOptions options) _responses;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return _responses(options);
  }

  @override
  void close({bool force = false}) {}
}

Dio _dioWith(_ScriptedAdapter adapter) => Dio()..httpClientAdapter = adapter;

void main() {
  test(
    'redirect to a different origin drops the Authorization header',
    () async {
      var call = 0;
      final adapter = _ScriptedAdapter((options) {
        call++;
        if (call == 1) {
          return ResponseBody.fromString(
            '',
            302,
            headers: {
              'location': ['http://other.example/target'],
            },
          );
        }
        return ResponseBody.fromString('', 204);
      });
      final transport = DAVTransport(
        uri: 'http://origin.example/base',
        user: 'user',
        password: 'pass',
        dio: _dioWith(adapter),
      );

      await transport.options('probe');

      expect(adapter.requests, hasLength(2));
      expect(adapter.requests[0].headers, contains('authorization'));
      expect(adapter.requests[1].uri.host, 'other.example');
      expect(adapter.requests[1].headers, isNot(contains('authorization')));
    },
  );

  test(
    'redirect within the same origin keeps the Authorization header',
    () async {
      var call = 0;
      final adapter = _ScriptedAdapter((options) {
        call++;
        if (call == 1) {
          return ResponseBody.fromString(
            '',
            302,
            headers: {
              'location': ['http://origin.example/base/moved'],
            },
          );
        }
        return ResponseBody.fromString('', 204);
      });
      final transport = DAVTransport(
        uri: 'http://origin.example/base',
        user: 'user',
        password: 'pass',
        dio: _dioWith(adapter),
      );

      await transport.options('probe');

      expect(adapter.requests, hasLength(2));
      expect(adapter.requests[1].headers, contains('authorization'));
    },
  );

  test(
    'a Digest challenge is found even behind a Basic www-authenticate line',
    () async {
      var call = 0;
      final adapter = _ScriptedAdapter((options) {
        call++;
        if (call == 1) {
          return ResponseBody.fromString(
            '',
            401,
            headers: {
              'www-authenticate': [
                'Basic realm="x"',
                'Digest realm="y", nonce="abc123", qop="auth", opaque="op1"',
              ],
            },
          );
        }
        return ResponseBody.fromString('', 204);
      });
      final transport = DAVTransport(
        uri: 'http://origin.example/base',
        user: 'user',
        password: 'pass',
        dio: _dioWith(adapter),
      );

      await transport.options('probe');

      expect(adapter.requests, hasLength(2));
      final retryAuth = adapter.requests[1].headers['authorization'] as String;
      expect(retryAuth, startsWith('Digest '));
      expect(retryAuth, contains('realm="y"'));
    },
  );

  test('a Digest retry does not use up one of the five redirects', () async {
    var call = 0;
    final adapter = _ScriptedAdapter((options) {
      call++;
      if (call == 1) {
        return ResponseBody.fromString(
          '',
          401,
          headers: {
            'www-authenticate': ['Digest realm="dav", nonce="abc"'],
          },
        );
      }
      if (call <= 6) {
        return ResponseBody.fromString(
          '',
          302,
          headers: {
            'location': ['/next/$call'],
          },
        );
      }
      return ResponseBody.fromString('', 204);
    });
    final transport = DAVTransport(
      uri: 'https://dav.example',
      user: 'user',
      password: 'pass',
      dio: _dioWith(adapter),
    );

    await transport.options('probe');
    expect(adapter.requests.last.uri.path, '/next/6');
  });

  test('the transport accepts the same bare @ as the settings form', () {
    final transport = DAVTransport(
      uri: 'https://me@mail.com:p@ss@dav.example.com/base',
      user: 'user',
      password: 'pass',
    );
    expect(transport.resolve('probe').host, 'dav.example.com');
  });

  test('a redirect loop still stops after five redirects', () async {
    final adapter = _ScriptedAdapter(
      (_) => ResponseBody.fromString(
        '',
        302,
        headers: {
          'location': ['/loop'],
        },
      ),
    );
    final transport = DAVTransport(
      uri: 'https://dav.example',
      user: 'user',
      password: 'pass',
      dio: _dioWith(adapter),
    );

    await expectLater(transport.options('probe'), throwsA(isA<DAVException>()));
    expect(adapter.requests, hasLength(6));
  });

  DAVTransport partialTransport(String contentRange) {
    final adapter = _ScriptedAdapter(
      (options) => ResponseBody.fromBytes(
        [1, 2, 3, 4],
        206,
        headers: {
          'content-range': [contentRange],
        },
      ),
    );
    return DAVTransport(
      uri: 'http://origin.example/base',
      user: 'user',
      password: 'pass',
      dio: _dioWith(adapter),
    );
  }

  test('a 206 that spans the whole object is read as the file', () async {
    final bytes = await partialTransport('bytes 0-3/4').get('backup.zip');

    expect(bytes, [1, 2, 3, 4]);
  });

  test('the bytes unit in Content-Range is case-insensitive', () async {
    final bytes = await partialTransport('Bytes 0-3/4').get('backup.zip');

    expect(bytes, [1, 2, 3, 4]);
  });

  test('an oversized Content-Range is reported as a failed download', () async {
    await expectLater(
      partialTransport('bytes 0-3/99999999999999999999').get('backup.zip'),
      throwsA(isA<DAVException>()),
    );
  });

  test('a 206 that covers only part of the object fails', () async {
    await expectLater(
      partialTransport('bytes 0-3/10').get('backup.zip'),
      throwsA(isA<DAVException>()),
    );
  });
}

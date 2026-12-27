import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fl_clash/common/constant.dart';
import 'package:fl_clash/core/desktop/helper_client.dart';
import 'package:fl_clash/core/desktop/launcher.dart';
import 'package:fl_clash/core/desktop/model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rust_api/rust_api.dart' as rust_api;

import 'fakes.dart';

const _sessionId = '0123456789abcdef0123456789abcdef';
const _coreSha256 =
    '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

void main() {
  test('reaches each edition where its service says it is', () {
    String source(String name) =>
        File('services/helper/src/$name.rs').readAsStringSync();

    final edition = source('edition');
    for (final pipe in [windowsHelperPipeName, concordWindowsHelperPipeName]) {
      expect(
        edition,
        contains('pub const WINDOWS_PIPE_NAME: &str = r"$pipe";'),
      );
    }
    for (final service in [appHelperService, concordHelperService]) {
      expect(edition, contains('SERVICE_NAME: &str = "$service";'));
    }
    final hub = source('service/hub');
    expect(
      hub,
      contains(
        '#[cfg(windows)]\n'
        'const PROTOCOL_VERSION: &str = "$windowsHelperProtocolVersion";',
      ),
    );
    expect(
      hub,
      contains(
        '#[cfg(not(windows))]\n'
        'const PROTOCOL_VERSION: &str = "$unixHelperProtocolVersion";',
      ),
    );
    expect(
      hub,
      contains('const CORE_PIPE_PREFIX: &str = r"$concordWindowsPipePrefix";'),
    );
    for (final path in [macOSConcordHelper, macOSConcordHelperSocket]) {
      expect(source('service/macos'), contains('"$path"'));
    }
  });

  test('resolves Windows Helper named pipe separately per edition', () {
    expect(
      HelperClient.windowsPipeNameFor(isWindows: true, isConcord: true),
      concordWindowsHelperPipeName,
    );
    expect(
      HelperClient.windowsPipeNameFor(isWindows: true, isConcord: false),
      windowsHelperPipeName,
    );
    expect(
      HelperClient.windowsPipeNameFor(isWindows: false, isConcord: true),
      isNull,
    );
    expect(
      HelperClient.windowsPipeNameFor(isWindows: false, isConcord: false),
      isNull,
    );
  });

  test('resolves the Linux Concord helper socket separately from standard', () {
    expect(
      HelperClient.socketPathFor(
        isMacOS: false,
        isLinux: true,
        isConcord: true,
      ),
      linuxConcordHelperSocket,
    );
    expect(
      HelperClient.socketPathFor(
        isMacOS: false,
        isLinux: true,
        isConcord: false,
      ),
      helperSocketPath,
    );
    expect(
      HelperClient.socketPathFor(
        isMacOS: true,
        isLinux: false,
        isConcord: true,
      ),
      macOSConcordHelperSocket,
    );
    expect(
      HelperClient.socketPathFor(
        isMacOS: false,
        isLinux: false,
        isConcord: true,
      ),
      isNull,
    );
  });

  test('treats a deleted Linux Concord helper executable as stale', () async {
    const installed = '/usr/libexec/myntra-concord/MyntraConcordHelper';
    HelperClient clientReturning(String body) => _client(
      _ResponseAdapter(
        (_) => ResponseBody.fromString(
          body,
          HttpStatus.ok,
          headers: {
            helperProtocolVersionHeader: [helperProtocolVersion],
          },
        ),
      ),
      expectedHelperPath: () => installed,
    );

    expect(
      await clientReturning(
        '$installed (deleted)',
      ).readiness(logFailure: false),
      HelperReadiness.notReady,
    );
    expect(
      await clientReturning(installed).readiness(logFailure: false),
      HelperReadiness.ready,
    );
  });

  test(
    'start returns a Helper lease identity with matching session and PID',
    () async {
      final adapter = _ResponseAdapter((options) {
        expect(options.path, endsWith('/start'));
        expect(options.data, {
          'address': r'\\.\pipe\MyntraCore_abc',
          'sessionId': _sessionId,
        });
        return _jsonResponse({'sessionId': _sessionId, 'pid': 6456});
      });
      final client = _client(adapter);

      final response = await client.start(
        address: r'\\.\pipe\MyntraCore_abc',
        sessionId: _sessionId,
      );

      expect(response.pid, 6456);
      expect(response.sessionId, _sessionId);
    },
  );

  test('start waits longer than a ping for the Helper to answer', () async {
    Duration? receiveTimeout;
    final client = _client(
      _ResponseAdapter((options) {
        receiveTimeout = options.receiveTimeout;
        return _jsonResponse({'sessionId': _sessionId, 'pid': 6456});
      }),
    );

    await client.start(address: 'test-address', sessionId: _sessionId);

    expect(receiveTimeout, HelperClient.startTimeout);
    expect(receiveTimeout, greaterThan(const Duration(seconds: 2)));
  });

  test('start surfaces the OS error the Helper attaches', () async {
    final client = _client(
      _ResponseAdapter(
        (_) => _jsonResponse({
          'code': 'processLaunchFailed',
          'message': 'spawn failed (os error 577)',
          'details': {'osError': 577},
        }, statusCode: 500),
      ),
    );

    await expectLater(
      client.start(address: 'test-address', sessionId: _sessionId),
      throwsA(
        isA<HelperException>()
            .having((error) => error.code, 'code', 'processLaunchFailed')
            .having((error) => error.details, 'details', {'osError': 577}),
      ),
    );
  });

  test('start rejects a response for another session', () async {
    final client = _client(
      _ResponseAdapter(
        (_) => _jsonResponse({
          'sessionId': 'fedcba9876543210fedcba9876543210',
          'pid': 6456,
        }),
      ),
    );

    await expectLater(
      client.start(address: 'test-address', sessionId: _sessionId),
      throwsA(
        isA<HelperException>().having(
          (error) => error.code,
          'code',
          'invalidResponse',
        ),
      ),
    );
  });

  test('stop waits out the Helper exit budget before giving up', () async {
    Duration? receiveTimeout;
    final client = _client(
      _ResponseAdapter((options) {
        receiveTimeout = options.receiveTimeout;
        return _jsonResponse({'sessionId': _sessionId, 'stopped': true});
      }),
    );

    await client.stop(_sessionId);

    expect(receiveTimeout, HelperClient.stopTimeout);
    expect(receiveTimeout, greaterThan(const Duration(milliseconds: 4500)));
  });

  test('matching stop parses a confirmed response', () async {
    final adapter = _ResponseAdapter((options) {
      expect(options.path, endsWith('/stop'));
      expect(options.data, {'sessionId': _sessionId});
      return _jsonResponse({'sessionId': _sessionId, 'stopped': true});
    });
    final client = _client(adapter);

    final response = await client.stop(_sessionId);

    expect(response.sessionId, _sessionId);
    expect(response.stopped, isTrue);
    expect(response.reason, isNull);
  });

  test('stop rejects an unknown unconfirmed reason', () async {
    final client = _client(
      _ResponseAdapter(
        (_) => _jsonResponse({
          'sessionId': _sessionId,
          'stopped': false,
          'reason': 'unknown',
        }),
      ),
    );

    await expectLater(
      client.stop(_sessionId),
      throwsA(
        isA<HelperException>().having(
          (error) => error.code,
          'code',
          'invalidResponse',
        ),
      ),
    );
  });

  test('session mismatch is typed and never reported as stopped', () async {
    final client = _client(
      _ResponseAdapter(
        (_) => _jsonResponse({
          'sessionId': _sessionId,
          'stopped': false,
          'reason': 'sessionMismatch',
        }, statusCode: 409),
      ),
    );

    await expectLater(
      client.stop(_sessionId),
      throwsA(
        isA<HelperException>().having(
          (error) => error.code,
          'code',
          'sessionMismatch',
        ),
      ),
    );
  });

  test('Helper lease stops only its immutable session', () async {
    final requestedSessions = <Object?>[];
    final client = _client(
      _ResponseAdapter((options) {
        if (options.path.endsWith('/start')) {
          return _jsonResponse({'sessionId': _sessionId, 'pid': 6456});
        }
        requestedSessions.add(options.data);
        return _jsonResponse({
          'sessionId': _sessionId,
          'stopped': false,
          'reason': 'notRunning',
        });
      }),
    );
    final launcher = HelperLauncher(client);
    final lease = await launcher.start(
      sessionId: _sessionId,
      address: 'test-address',
    );

    final result = await lease.stop(const Duration(seconds: 1));

    expect(lease.owner, CoreProcessOwner.helper);
    expect(lease.pid, 6456);
    expect(requestedSessions, [
      {'sessionId': _sessionId},
    ]);
    expect(result.stopped, isFalse);
    expect(result.exitConfirmed, isTrue);
  });

  test('Helper lease retries stop after a transport failure', () async {
    var stopRequests = 0;
    final client = _client(
      _ResponseAdapter((options) {
        if (options.path.endsWith('/start')) {
          return _jsonResponse({'sessionId': _sessionId, 'pid': 6456});
        }
        stopRequests++;
        if (stopRequests == 1) {
          throw DioException(
            requestOptions: options,
            type: DioExceptionType.connectionError,
          );
        }
        return _jsonResponse({
          'sessionId': _sessionId,
          'stopped': false,
          'reason': 'notRunning',
        });
      }),
    );
    final launcher = HelperLauncher(client, livenessProbe: (_) async => true);
    final lease = await launcher.start(
      sessionId: _sessionId,
      address: 'test-address',
    );

    await expectLater(
      lease.stop(const Duration(seconds: 1)),
      throwsA(
        isA<HelperException>().having(
          (error) => error.code,
          'code',
          'transportError',
        ),
      ),
    );
    final result = await lease.stop(const Duration(seconds: 1));

    expect(stopRequests, 2);
    expect(result.stopped, isFalse);
    expect(result.exitConfirmed, isTrue);
  });

  test(
    'Helper lease confirms the exit of a Core whose Helper is gone',
    () async {
      var stopRequests = 0;
      final probedPids = <int>[];
      final client = _client(
        _ResponseAdapter((options) {
          if (options.path.endsWith('/start')) {
            return _jsonResponse({'sessionId': _sessionId, 'pid': 6456});
          }
          stopRequests++;
          throw DioException(
            requestOptions: options,
            type: DioExceptionType.connectionError,
          );
        }),
      );
      final launcher = HelperLauncher(
        client,
        livenessProbe: (pid) async {
          probedPids.add(pid);
          return false;
        },
      );
      final lease = await launcher.start(
        sessionId: _sessionId,
        address: 'test-address',
      );

      final result = await lease.stop(const Duration(seconds: 1));
      final repeated = await lease.stop(const Duration(seconds: 1));

      expect(probedPids, [6456]);
      expect(stopRequests, 1);
      expect(result.stopped, isFalse);
      expect(result.exitConfirmed, isTrue);
      expect(repeated, result);
    },
  );

  test(
    'Helper lease keeps owning a live Core when only the Helper is gone',
    () async {
      final client = _client(
        _ResponseAdapter((options) {
          if (options.path.endsWith('/start')) {
            return _jsonResponse({'sessionId': _sessionId, 'pid': 6456});
          }
          return _jsonResponse({
            'code': 'coreStopFailed',
            'message': 'Helper could not stop the Core',
          }, statusCode: HttpStatus.conflict);
        }),
      );
      final launcher = HelperLauncher(
        client,
        livenessProbe: (_) async => false,
      );
      final lease = await launcher.start(
        sessionId: _sessionId,
        address: 'test-address',
      );

      await expectLater(
        lease.stop(const Duration(seconds: 1)),
        throwsA(
          isA<HelperException>().having(
            (error) => error.code,
            'code',
            'coreStopFailed',
          ),
        ),
      );
    },
  );

  test(
    'Helper launcher compensates an uncertain start with exact stop',
    () async {
      final requests = <RequestOptions>[];
      final client = _client(
        _ResponseAdapter((options) {
          requests.add(options);
          if (options.path.endsWith('/start')) {
            throw DioException(
              requestOptions: options,
              type: DioExceptionType.connectionError,
            );
          }
          return _jsonResponse({
            'sessionId': _sessionId,
            'stopped': false,
            'reason': 'notRunning',
          });
        }),
      );
      final launcher = HelperLauncher(client);

      await expectLater(
        launcher.start(sessionId: _sessionId, address: 'test-address'),
        throwsA(isA<HelperException>()),
      );

      expect(requests.map((request) => request.path), [
        endsWith('/start'),
        endsWith('/stop'),
      ]);
      expect(requests.last.data, {'sessionId': _sessionId});
    },
  );

  test('ping requires this protocol and the expected Helper path', () async {
    final adapter = _ResponseAdapter((options) {
      expect(options.queryParameters, {'coreSha256': _coreSha256});
      return ResponseBody.fromString(
        r'C:\Program Files\FlClash\FlClashHelperService.exe',
        200,
        headers: {
          helperProtocolVersionHeader: [helperProtocolVersion],
          Headers.contentTypeHeader: ['text/plain'],
        },
      );
    });
    final client = _client(
      adapter,
      expectedHelperPath: () =>
          r'C:\Program Files\FlClash\FlClashHelperService.exe',
    );

    expect(await client.readiness(), HelperReadiness.ready);
  });

  test('connection refusal reports a not-ready Helper', () async {
    final client = _client(
      _ResponseAdapter(
        (options) => throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
        ),
      ),
    );

    expect(await client.readiness(), HelperReadiness.notReady);
  });

  test('ping rejects a Helper with the wrong protocol', () async {
    final client = _client(
      _ResponseAdapter(
        (_) => ResponseBody.fromString(
          r'C:\Helper.exe',
          HttpStatus.ok,
          headers: {
            helperProtocolVersionHeader: ['5'],
            Headers.contentTypeHeader: ['text/plain'],
          },
        ),
      ),
    );

    expect(await client.readiness(), HelperReadiness.notReady);
  });

  test('ping rejects a Helper at the wrong path', () async {
    final client = _client(
      _ResponseAdapter(
        (_) => ResponseBody.fromString(
          r'C:\OtherHelper.exe',
          HttpStatus.ok,
          headers: {
            helperProtocolVersionHeader: [helperProtocolVersion],
            Headers.contentTypeHeader: ['text/plain'],
          },
        ),
      ),
    );

    expect(await client.readiness(), HelperReadiness.notReady);
  });

  test(
    'ping rejects a Helper built for another Core without hashing',
    () async {
      final client = _client(
        _ResponseAdapter(
          (_) => _jsonResponse({
            'code': 'coreSha256Mismatch',
            'message': 'Core SHA256 mismatch',
          }, statusCode: HttpStatus.conflict),
        ),
      );

      expect(await client.readiness(), HelperReadiness.notReady);
    },
  );

  test(
    'ping reports a not-ready Helper when the Core is inaccessible',
    () async {
      final client = _client(
        _ResponseAdapter(
          (_) => ResponseBody.fromString(
            'Core executable not found',
            HttpStatus.conflict,
            headers: {
              helperProtocolVersionHeader: [helperProtocolVersion],
              Headers.contentTypeHeader: ['text/plain'],
            },
          ),
        ),
      );

      expect(await client.readiness(), HelperReadiness.notReady);
    },
  );

  test(
    'ping reports notReady for a conflict with an unknown protocol',
    () async {
      final client = _client(
        _ResponseAdapter(
          (_) => ResponseBody.fromString(
            'unrecognized conflict body',
            HttpStatus.conflict,
            headers: {
              helperProtocolVersionHeader: ['5'],
              Headers.contentTypeHeader: ['text/plain'],
            },
          ),
        ),
      );

      expect(await client.readiness(), HelperReadiness.notReady);
    },
  );

  test('missing manifest never probes the Helper', () async {
    final adapter = _ResponseAdapter(
      (_) => throw StateError('ping should not be sent'),
    );
    final client = _client(adapter, readCoreSha256: () async => '');

    expect(await client.readiness(), HelperReadiness.manifestMissing);
    expect(adapter.requestCount, 0);
  });

  test('the bundled manifest SHA is read only once across probes', () async {
    var reads = 0;
    final client = _client(
      _ResponseAdapter(
        (_) => ResponseBody.fromString(
          r'C:\Helper.exe',
          HttpStatus.ok,
          headers: {
            helperProtocolVersionHeader: [helperProtocolVersion],
            Headers.contentTypeHeader: ['text/plain'],
          },
        ),
      ),
      readCoreSha256: () async {
        reads++;
        return _coreSha256;
      },
    );

    expect(await client.readiness(), HelperReadiness.ready);
    expect(await client.readiness(), HelperReadiness.ready);
    expect(reads, 1);
  });

  test('an unreadable manifest is retried on the next probe', () async {
    var reads = 0;
    final client = _client(
      _ResponseAdapter(
        (_) => ResponseBody.fromString(
          r'C:\Helper.exe',
          HttpStatus.ok,
          headers: {
            helperProtocolVersionHeader: [helperProtocolVersion],
            Headers.contentTypeHeader: ['text/plain'],
          },
        ),
      ),
      readCoreSha256: () async {
        reads++;
        return reads == 1 ? '' : _coreSha256;
      },
    );

    expect(await client.readiness(), HelperReadiness.manifestMissing);
    expect(await client.readiness(), HelperReadiness.ready);
    expect(reads, 2);
  });

  test('a throwing manifest read reports a missing manifest', () async {
    final adapter = _ResponseAdapter(
      (_) => throw StateError('ping should not be sent'),
    );
    final client = _client(
      adapter,
      readCoreSha256: () async => throw const FileSystemException('locked'),
    );

    expect(await client.readiness(), HelperReadiness.manifestMissing);
    expect(adapter.requestCount, 0);
  });

  test('an HTTP Helper response reports notReady', () async {
    final client = _client(
      _ResponseAdapter(
        (_) => ResponseBody.fromString('broken helper', HttpStatus.badGateway),
      ),
    );

    expect(await client.readiness(), HelperReadiness.notReady);
  });

  test('invalid session IDs are rejected before the request', () async {
    final adapter = _ResponseAdapter(
      (_) => _jsonResponse({'sessionId': _sessionId, 'pid': 1}),
    );
    final client = _client(adapter);

    await expectLater(
      client.start(address: 'test-address', sessionId: 'ABCDEF'),
      throwsA(isA<HelperException>()),
    );
    expect(adapter.requestCount, 0);
  });

  test('launcher resolver uses Helper only while it is ready', () async {
    final direct = FakeLauncher(owner: CoreProcessOwner.direct, pid: 1);
    final helper = FakeLauncher(owner: CoreProcessOwner.helper, pid: 2);
    var helperReadiness = HelperReadiness.ready;
    final resolver = HelperLauncherResolver(
      hasHelper: true,
      directLauncher: direct,
      helperLauncher: helper,
      helperReady: () async => helperReadiness,
    );

    final resolved = await resolver.resolve();
    expect(resolved, isA<FallbackCoreLauncher>());
    final fallback = resolved as FallbackCoreLauncher;
    expect(fallback.primary, same(helper));
    expect(fallback.fallback, same(direct));
    helperReadiness = HelperReadiness.notReady;
    expect(await resolver.resolve(), same(direct));
    helperReadiness = HelperReadiness.manifestMissing;
    expect(await resolver.resolve(), same(direct));
  });

  test('launcher resolver never probes Helper without one installed', () async {
    final direct = FakeLauncher(owner: CoreProcessOwner.direct, pid: 1);
    final helper = FakeLauncher(owner: CoreProcessOwner.helper, pid: 2);
    var readyCalls = 0;
    final resolver = HelperLauncherResolver(
      hasHelper: false,
      directLauncher: direct,
      helperLauncher: helper,
      helperReady: () async {
        readyCalls++;
        return HelperReadiness.ready;
      },
    );

    expect(await resolver.resolve(), same(direct));
    expect(readyCalls, 0);
  });

  group('FallbackCoreLauncher', () {
    test('returns the Helper lease when the Helper starts the Core', () async {
      final helper = FakeLauncher(owner: CoreProcessOwner.helper, pid: 2);
      final direct = FakeLauncher(owner: CoreProcessOwner.direct, pid: 3);
      final launcher = FallbackCoreLauncher(primary: helper, fallback: direct);

      final lease = await launcher.start(
        sessionId: _sessionId,
        address: 'test-address',
      );

      expect(lease, same(helper.lease));
      expect(helper.startCount, 1);
      expect(direct.startCount, 0);
    });

    test(
      'falls back to the direct Core when the Helper cannot verify the Core',
      () async {
        final helper = FakeLauncher(owner: CoreProcessOwner.helper, pid: 2)
          ..startError = const HelperException(
            code: 'coreVerificationFailed',
            message: 'Core executable SHA256 mismatch',
          );
        final direct = FakeLauncher(owner: CoreProcessOwner.direct, pid: 3);
        final launcher = FallbackCoreLauncher(
          primary: helper,
          fallback: direct,
        );

        final lease = await launcher.start(
          sessionId: _sessionId,
          address: 'test-address',
        );

        expect(lease, same(direct.lease));
        expect(lease.owner, CoreProcessOwner.direct);
        expect(helper.startCount, 1);
        expect(direct.startCount, 1);
      },
    );

    test(
      'falls back to the direct Core when the Helper fails to spawn the Core',
      () async {
        final helper = FakeLauncher(owner: CoreProcessOwner.helper, pid: 2)
          ..startError = const HelperException(
            code: 'processLaunchFailed',
            message: 'unable to spawn the Core',
          );
        final direct = FakeLauncher(owner: CoreProcessOwner.direct, pid: 3);
        final launcher = FallbackCoreLauncher(
          primary: helper,
          fallback: direct,
        );

        final lease = await launcher.start(
          sessionId: _sessionId,
          address: 'test-address',
        );

        expect(lease, same(direct.lease));
        expect(lease.owner, CoreProcessOwner.direct);
        expect(helper.startCount, 1);
        expect(direct.startCount, 1);
      },
    );

    test('does not fall back for ambiguous Helper start failures', () async {
      final helper = FakeLauncher(owner: CoreProcessOwner.helper, pid: 2)
        ..startError = const HelperException(
          code: 'transportError',
          message: 'Helper start request failed',
        );
      final direct = FakeLauncher(owner: CoreProcessOwner.direct, pid: 3);
      final launcher = FallbackCoreLauncher(primary: helper, fallback: direct);

      await expectLater(
        launcher.start(sessionId: _sessionId, address: 'test-address'),
        throwsA(isA<HelperException>()),
      );
      expect(helper.startCount, 1);
      expect(direct.startCount, 0);
    });
  });

  group('HelperPipeHttpClientAdapter', () {
    test(
      'forwards GET query, POST JSON body, headers, and status over pipe',
      () async {
        final calls =
            <
              ({
                String pipeName,
                String method,
                String path,
                List<(String, String)> headers,
                Uint8List? body,
                BigInt timeoutMs,
              })
            >[];
        final adapter = HelperPipeHttpClientAdapter(
          pipeName: concordWindowsHelperPipeName,
          request:
              ({
                required String pipeName,
                required String method,
                required String path,
                required List<(String, String)> headers,
                Uint8List? body,
                required BigInt timeoutMs,
              }) async {
                calls.add((
                  pipeName: pipeName,
                  method: method,
                  path: path,
                  headers: headers,
                  body: body,
                  timeoutMs: timeoutMs,
                ));
                if (path.startsWith('/ping')) {
                  return rust_api.HelperPipeResponse(
                    status: HttpStatus.ok,
                    headers: [
                      ('X-FlClash-Helper-Protocol', helperProtocolVersion),
                      ('Content-Type', 'text/plain'),
                    ],
                    body: Uint8List.fromList(utf8.encode(r'C:\Helper.exe')),
                  );
                }
                if (path == '/start') {
                  return rust_api.HelperPipeResponse(
                    status: HttpStatus.ok,
                    headers: const [('Content-Type', 'application/json')],
                    body: Uint8List.fromList(
                      utf8.encode(
                        jsonEncode({'sessionId': _sessionId, 'pid': 7788}),
                      ),
                    ),
                  );
                }
                return rust_api.HelperPipeResponse(
                  status: HttpStatus.conflict,
                  headers: const [('Content-Type', 'application/json')],
                  body: Uint8List.fromList(
                    utf8.encode(
                      jsonEncode({
                        'sessionId': _sessionId,
                        'stopped': false,
                        'reason': 'sessionMismatch',
                      }),
                    ),
                  ),
                );
              },
        );
        final client = HelperClient(
          dio: Dio()..httpClientAdapter = adapter,
          baseUrl: 'http://$concordHelperService',
          expectedHelperPath: () => r'C:\Helper.exe',
          readCoreSha256: () async => _coreSha256,
        );

        expect(await client.readiness(), HelperReadiness.ready);
        final started = await client.start(
          address: '$concordWindowsPipePrefix$_sessionId',
          sessionId: _sessionId,
        );
        expect(started.pid, 7788);
        expect(started.sessionId, _sessionId);

        await expectLater(
          client.stop(_sessionId),
          throwsA(
            isA<HelperException>().having(
              (error) => error.code,
              'code',
              'sessionMismatch',
            ),
          ),
        );

        expect(calls, hasLength(3));
        expect(calls[0].pipeName, concordWindowsHelperPipeName);
        expect(calls[0].method, 'GET');
        expect(calls[0].path, '/ping?coreSha256=$_coreSha256');
        expect(calls[0].body, isNull);
        expect(calls[1].method, 'POST');
        expect(calls[1].path, '/start');
        expect(jsonDecode(utf8.decode(calls[1].body!)), {
          'address': '$concordWindowsPipePrefix$_sessionId',
          'sessionId': _sessionId,
        });
        expect(
          calls[1].headers.any(
            (header) =>
                header.$1.toLowerCase() == Headers.contentTypeHeader &&
                header.$2.contains('application/json'),
          ),
          isTrue,
        );
        expect(
          calls[1].timeoutMs,
          greaterThanOrEqualTo(
            BigInt.from(HelperClient.startTimeout.inMilliseconds),
          ),
        );
      },
    );

    test(
      'maps pipe errors to transportError and honors cancellation',
      () async {
        final failingAdapter = HelperPipeHttpClientAdapter(
          pipeName: windowsHelperPipeName,
          request:
              ({
                required String pipeName,
                required String method,
                required String path,
                required List<(String, String)> headers,
                Uint8List? body,
                required BigInt timeoutMs,
              }) async {
                throw StateError('pipe unavailable');
              },
        );
        final failingClient = HelperClient(
          dio: Dio()..httpClientAdapter = failingAdapter,
          baseUrl: 'http://$appHelperService',
          expectedHelperPath: () => r'C:\Helper.exe',
          readCoreSha256: () async => _coreSha256,
        );
        expect(
          await failingClient.readiness(logFailure: false),
          HelperReadiness.notReady,
        );
        await expectLater(
          failingClient.start(address: 'addr', sessionId: _sessionId),
          throwsA(
            isA<HelperException>().having(
              (error) => error.code,
              'code',
              'transportError',
            ),
          ),
        );

        final hanging = Completer<rust_api.HelperPipeResponse>();
        final slowClient = HelperClient(
          dio: Dio()
            ..httpClientAdapter = HelperPipeHttpClientAdapter(
              pipeName: windowsHelperPipeName,
              request:
                  ({
                    required String pipeName,
                    required String method,
                    required String path,
                    required List<(String, String)> headers,
                    Uint8List? body,
                    required BigInt timeoutMs,
                  }) => hanging.future,
            ),
          baseUrl: 'http://$appHelperService',
          expectedHelperPath: () => r'C:\Helper.exe',
          readCoreSha256: () async => _coreSha256,
        );
        expect(
          await slowClient.readiness(
            timeout: const Duration(milliseconds: 20),
            logFailure: false,
          ),
          HelperReadiness.notReady,
        );
      },
    );
  });
}

HelperClient _client(
  _ResponseAdapter adapter, {
  String Function()? expectedHelperPath,
  Future<String> Function()? readCoreSha256,
}) {
  final dio = Dio()..httpClientAdapter = adapter;
  return HelperClient(
    dio: dio,
    expectedHelperPath: expectedHelperPath ?? () => r'C:\Helper.exe',
    readCoreSha256: readCoreSha256 ?? () async => _coreSha256,
  );
}

ResponseBody _jsonResponse(Map<String, Object?> body, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );
}

final class _ResponseAdapter implements HttpClientAdapter {
  final ResponseBody Function(RequestOptions options) response;
  int requestCount = 0;

  _ResponseAdapter(this.response);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requestCount++;
    return response(options);
  }

  @override
  void close({bool force = false}) {}
}

import 'dart:convert';
import 'dart:io';

import 'package:dio/io.dart';
import 'package:fl_clash/common/http.dart';
import 'package:fl_clash/common/request.dart';
import 'package:fl_clash/core/desktop/concord_service.dart';
import 'package:fl_clash/core/desktop/concord_session_rpc.dart';
import 'package:fl_clash/core/desktop/lifecycle.dart';
import 'package:fl_clash/core/desktop/model.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../core/desktop/fake_concord_helper.dart';
import '../core/desktop/fakes.dart';

class _Lifecycle extends Mock implements DesktopCoreLifecycleController {}

/// A Concord session on a fake transport, stopped until [start]. Its local
/// port is [port], and [helper] stands in for the one that keeps the block.
class FakeConcord {
  FakeConcord._(this.service, this._transport, this.helper, this._home);

  static Future<FakeConcord> open({int port = 0, bool guarded = false}) async {
    final transport = FakeDesktopCoreTransport.connected();
    final lifecycle = _Lifecycle();
    const settled = CoreLifecycleResult(
      revision: 1,
      outcome: CoreLifecycleOutcome.applied,
    );
    when(() => lifecycle.crashEvents).thenAnswer((_) => const Stream.empty());
    when(lifecycle.stop).thenAnswer((_) async => settled);
    when(lifecycle.close).thenAnswer((_) async => settled);
    final results = <String, ConcordJson>{
      'core.hello': {
        'protocol': 1,
        'methods': ['config.apply', 'engine.state'],
        'limits': {'maxMessage': 4096},
      },
      'core.capabilities': {
        'features': {'tun': false},
        'proxyTypes': ['ss'],
        'ruleTypes': ['MATCH'],
      },
      'config.general': {'mixedPort': port, 'fellBack': false},
      'engine.state': {
        'sub': 1,
        'snapshot': {'state': 'running'},
      },
      'config.validate': {'issues': []},
      'config.apply': {'warnings': []},
    };
    transport.onSend = (raw) {
      final request = jsonDecode(raw) as ConcordJson;
      final id = request['id'];
      if (id == null) return;
      final method = request['method'] as String;
      transport.addJson({
        'jsonrpc': '2.0',
        'id': id,
        'result':
            results[method] ??
            (method.endsWith('.watch')
                ? {'sub': 100 + (id as int)}
                : <String, Object?>{}),
      });
    };
    final helper = guarded ? FakeConcordHelper() : null;
    final service = ConcordService.test(
      lifecycle,
      transport,
      guard: helper?.client,
    );
    final home = await Directory.systemTemp.createTemp('fake-concord-');
    final fake = FakeConcord._(service, transport, helper, home);
    addTearDown(fake._close);
    await service.initialize(home.path);
    return fake;
  }

  final ConcordService service;
  final FakeConcordHelper? helper;
  final FakeDesktopCoreTransport _transport;
  final Directory _home;

  Future<void> start() async {
    await service.setupConfig(
      const SetupParams(
        selectedMap: {},
        options: CoreOptions(testUrl: 'https://example.test'),
      ),
    );
    await service.startListener();
  }

  Future<void> _close() async {
    await service.close();
    await _transport.close();
    await _home.delete(recursive: true);
  }
}

typedef Connection = ({String host, bool proxied});

/// The app's own route rules over real sockets, with every address landing on
/// [port] here. https goes out as plain text, so a plain server can answer it.
class LoopbackHttpOverrides extends FlClashHttpOverrides {
  LoopbackHttpOverrides(super.container, this.port);

  final int port;
  final connections = <Connection>[];

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return super.createHttpClient(context)
      ..connectionFactory = (uri, proxyHost, _) =>
          (HttpOverrides.current! as LoopbackHttpOverrides)._connect((
            host: uri.host,
            proxied: proxyHost != null,
          ));
  }

  /// Asked of the overrides in place now: the shared [request] keeps the
  /// clients an earlier test made.
  Future<ConnectionTask<Socket>> _connect(Connection connection) {
    connections.add(connection);
    return Socket.startConnect(InternetAddress.loopbackIPv4, port);
  }

  void install() {
    final previous = HttpOverrides.current;
    HttpOverrides.global = this;
    request.dio.httpClientAdapter = IOHttpClientAdapter();
    addTearDown(() => HttpOverrides.global = previous);
  }
}

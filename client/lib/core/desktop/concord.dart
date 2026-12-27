import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:async/async.dart';
import 'package:fl_clash/common/concord_home.dart';
import 'package:fl_clash/common/constant.dart';
import 'package:fl_clash/common/yaml.dart';
import 'package:flutter/foundation.dart' show listEquals, visibleForTesting;
import 'package:rust_api/rust_api.dart';
import 'package:yaml/yaml.dart' show YamlException;

import 'concord_diagnostics.dart';
import 'concord_links.dart';
import 'concord_network.dart';
import 'concord_rpc.dart';
import 'launcher.dart';
import 'model.dart';
import 'transport.dart';

const _timeout = Duration(seconds: 10);

final class ConcordDesktop {
  final String executable;
  final IpcServerBinder? _bind;
  final String Function()? _addressFactory;

  const ConcordDesktop(
    this.executable, {
    @visibleForTesting IpcServerBinder? bind,
    @visibleForTesting String Function()? addressFactory,
  }) : _bind = bind,
       _addressFactory = addressFactory;

  Future<String?> validate(String path) => _run((rpc, home) async {
    final profile = await File(path).copy('${home.path}/profile.yaml');
    return rpc.validate(profile.path).timeout(_timeout);
  });

  Future<List<List<Map<String, dynamic>>>> decodeShareLinks(
    List<String> links,
  ) => _run((rpc, _) => rpc.decodeShareLinks(links));

  Future<void> validateProxies(List<Map<String, dynamic>> proxies) =>
      _run((rpc, _) async {
        final result = await rpc
            ._call('validate.proxies', {'proxies': proxies})
            .timeout(_timeout);
        if ((result['issues'] as List).isNotEmpty) {
          throw const FormatException('Invalid Concord profile');
        }
      });

  Future<void> forwardLocal({
    required int proxyPort,
    required int originPort,
    required Future<void> Function() whileRunning,
  }) => _run((rpc, home) async {
    final config = File('${home.path}/config.yaml');
    await config.writeAsString(
      'mixed-port: $proxyPort\n'
      'allow-lan: false\n'
      'bind-address: 127.0.0.1\n'
      'rules:\n'
      '  - AND,((IP-CIDR,127.0.0.1/32,no-resolve),(DST-PORT,$originPort)),DIRECT\n'
      '  - MATCH,REJECT\n',
    );
    final issue = await rpc.validate(config.path).timeout(_timeout);
    if (issue != null) {
      throw FormatException(issue);
    }
    await rpc.apply(config.path);
    await rpc.command('engine.start');
    await whileRunning();
    await rpc.command('engine.stop');
  });

  Future<ConcordProfile> load(String path) async =>
      loadContent(await File(path).readAsString());

  Future<ConcordProfile> loadContent(String source) async {
    final port = await reserveLoopbackPort();
    final config = await Isolate.run(() => buildConcordProfile(source, port));
    final rpc = await _open();
    try {
      final file = File('${rpc.home.path}/config.yaml');
      await file.writeAsString(config.content);
      final issue = await rpc.validate(file.path).timeout(_timeout);
      if (issue != null) {
        throw const FormatException('Invalid Concord profile');
      }
      await rpc.apply(file.path);
      await file.delete();
      final group = await rpc.group();
      if (!listEquals(group.nodes, config.names) ||
          !group.nodes.contains(group.selected)) {
        throw const FormatException('Missing selector');
      }
      await rpc.command('engine.start');
      final engine = (await rpc.hello())['engine'] as Map;
      if (engine['state'] != 'running' ||
          (engine['faults'] as List?)?.isNotEmpty == true) {
        throw StateError('Concord could not start its listener');
      }
      final telemetry = ConcordTelemetryBridge(rpc.client);
      await telemetry.start().timeout(_timeout);
      return _Profile(rpc, telemetry, port, group.nodes, group.selected);
    } catch (_) {
      await rpc.close();
      rethrow;
    }
  }

  Future<T> _run<T>(Future<T> Function(_Session, Directory) action) async {
    final rpc = await _open();
    try {
      return await action(rpc, rpc.home);
    } finally {
      await rpc.close();
    }
  }

  Future<_Session> _open() async {
    final home = await Directory.systemTemp.createTemp('myntra-concord-');
    CoreProcessLease? lease;
    try {
      await protectConcordHome(home);
      if (_bind != null || Platform.isWindows) {
        return await _openIpc(home, (started) => lease = started);
      }
      return await _openUnix(home, (started) => lease = started);
    } catch (_) {
      await _release(home, lease);
      rethrow;
    }
  }

  Future<_Session> _openUnix(
    Directory home,
    void Function(CoreProcessLease) recordLease,
  ) async {
    Socket? socket;
    final socketPath = _addressFactory?.call() ?? freshConcordUnixSocketPath();
    final listener = await ServerSocket.bind(
      InternetAddress(socketPath, type: InternetAddressType.unix),
      0,
    );
    try {
      final token = createCoreSessionId();
      final process = await Process.start(executable, [socketPath]);
      final lease = DirectCoreLease(sessionId: token, process: process);
      recordLease(lease);
      unawaited(process.stdout.drain<void>());
      unawaited(process.stderr.drain<void>());
      process.stdin.writeln(token);
      await process.stdin.close().timeout(_timeout);
      socket = await listener.first.timeout(_timeout);
      final rpc = _Session(
        SocketConcordTransport(socket),
        home,
        lease,
        process.exitCode,
      );
      await rpc.connect(token).timeout(_timeout);
      return rpc;
    } catch (_) {
      socket?.destroy();
      rethrow;
    } finally {
      await listener.close();
      try {
        await File(socketPath).delete();
      } on FileSystemException {
        // Already unlinked.
      }
    }
  }

  Future<_Session> _openIpc(
    Directory home,
    void Function(CoreProcessLease) recordLease,
  ) async {
    final address = _addressFactory?.call() ?? freshConcordPipeName();
    final server = await (_bind ?? _bindIpcServer)(address);
    final transport = _IpcServerFrameTransport(server);
    try {
      server.expectPeerPidPending();
      final token = createCoreSessionId();
      final process = await Process.start(executable, [address]);
      final lease = DirectCoreLease(sessionId: token, process: process);
      recordLease(lease);
      server.setExpectedPid(pid: process.pid);
      unawaited(process.stdout.drain<void>());
      unawaited(process.stderr.drain<void>());
      process.stdin.writeln(token);
      await process.stdin.close().timeout(_timeout);
      await transport.connected.timeout(_timeout);
      final rpc = _Session(transport, home, lease, process.exitCode);
      await rpc.connect(token).timeout(_timeout);
      return rpc;
    } catch (_) {
      await transport.close();
      rethrow;
    }
  }

  static Future<IpcServer> _bindIpcServer(String address) {
    return IpcServer.bind(address: address);
  }
}

Future<void> _release(Directory home, CoreProcessLease? lease) async {
  try {
    if (lease != null && !(await lease.stop(_timeout)).exitConfirmed) {
      throw StateError('Concord did not stop');
    }
  } finally {
    await home.delete(recursive: true);
  }
}

Future<int> reserveLoopbackPort() async {
  final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = socket.port;
  await socket.close();
  return port;
}

const _selector = 'Myntra-Select';

/// Import inline outbounds only; never inherit the source's network settings.
@visibleForTesting
({String content, List<String> names}) buildConcordProfile(
  String source,
  int port, {
  ConcordNetworkOptions? network,
}) {
  final Object? document;
  try {
    document = loadPlainYaml(source);
  } on YamlException {
    throw const FormatException('Invalid YAML');
  }
  final nodes = document is Map ? document['proxies'] : null;
  if (nodes is! List || nodes.isEmpty) {
    throw const FormatException('No inline proxies');
  }
  final names = <String>{};
  for (final node in nodes) {
    if (node is! Map ||
        node['server'] is! String ||
        node['type'] is! String ||
        (node['type'] as String).toLowerCase() == 'direct') {
      throw const FormatException('Invalid proxy');
    }
    final name = node['name'];
    if (name is! String ||
        name.trim().isEmpty ||
        !names.add(name) ||
        const {
          _selector,
          'GLOBAL',
          'DIRECT',
          'REJECT',
          'PASS',
        }.contains(name)) {
      throw const FormatException('Invalid proxy name');
    }
  }
  final content = jsonEncode({
    'mixed-port': port,
    'bind-address': '127.0.0.1',
    'allow-lan': false,
    if (network != null) ...buildConcordNetworkConfig(network),
    'proxies': nodes,
    'proxy-groups': [
      {'name': _selector, 'type': 'select', 'proxies': names.toList()},
    ],
    'rules': [
      'NETWORK,TCP,$_selector',
      'NETWORK,UDP,$_selector',
      'MATCH,REJECT',
    ],
  });
  return (content: content, names: names.toList());
}

abstract interface class ConcordProfile {
  int get port;
  List<String> get nodes;
  String get selected;
  Future<int> get exitCode;
  ConcordTelemetryBridge? get telemetry;
  Future<void> select(String name);
  Future<void> close();
}

final class _Profile implements ConcordProfile {
  final _Session _rpc;
  @override
  final ConcordTelemetryBridge telemetry;
  @override
  final int port;
  @override
  final List<String> nodes;
  @override
  String selected;
  @override
  Future<int> get exitCode => _rpc.exitCode;
  bool _selecting = false;

  _Profile(this._rpc, this.telemetry, this.port, this.nodes, this.selected);

  @override
  Future<void> select(String name) async {
    if (_selecting || !nodes.contains(name)) {
      throw StateError('Invalid selection');
    }
    _selecting = true;
    try {
      await _rpc
          ._call('proxy.select', {'group': _selector, 'proxy': name})
          .timeout(_timeout);
      final group = await _rpc.group();
      if (group.selected != name) {
        throw StateError('Selection was not applied');
      }
      selected = name;
    } catch (_) {
      await close();
      rethrow;
    } finally {
      _selecting = false;
    }
  }

  @override
  Future<void> close() async {
    await telemetry.close();
    await _rpc.close();
  }
}

final class _IpcServerFrameTransport implements ConcordFrameTransport {
  final IpcServer _server;
  final StreamController<Uint8List> _incoming = StreamController<Uint8List>();
  final Completer<void> _connected = Completer<void>();
  late final StreamQueue<Uint8List> _queue;
  late final StreamSubscription<IpcEvent> _events;
  bool _closed = false;

  _IpcServerFrameTransport(this._server) {
    _queue = StreamQueue<Uint8List>(_incoming.stream);
    _events = _server.events().listen(
      _handleEvent,
      onError: _fail,
      onDone: _done,
    );
  }

  Future<void> get connected => _connected.future;

  void _handleEvent(IpcEvent event) {
    if (_closed) return;
    switch (event.kind) {
      case IpcEventKind.connected:
        if (!_connected.isCompleted) {
          _connected.complete();
        }
      case IpcEventKind.message:
        if (!_incoming.isClosed) {
          _incoming.add(event.payload);
        }
      case IpcEventKind.disconnected:
        final error = event.error == null
            ? StateError('Concord IPC disconnected')
            : StateError('IPC error: ${event.error}');
        if (!_connected.isCompleted) {
          _connected.completeError(error);
        }
        if (!_incoming.isClosed) {
          if (event.error != null) {
            _incoming.addError(error);
          }
          unawaited(_incoming.close());
        }
      case IpcEventKind.failed:
        _fail(StateError('IPC error: ${event.error}'), StackTrace.current);
    }
  }

  void _fail(Object error, StackTrace stackTrace) {
    if (_closed) return;
    if (!_connected.isCompleted) {
      _connected.completeError(error, stackTrace);
    }
    if (!_incoming.isClosed) {
      _incoming.addError(error, stackTrace);
      unawaited(_incoming.close());
    }
  }

  void _done() {
    if (_closed) return;
    if (!_connected.isCompleted) {
      _connected.completeError(
        StateError('Concord IPC server stopped unexpectedly'),
      );
    }
    if (!_incoming.isClosed) {
      unawaited(_incoming.close());
    }
  }

  @override
  Future<Uint8List> readFrame(int maxBytes) async {
    if (!await _queue.hasNext) {
      throw const FormatException('Missing Concord frame header');
    }
    final frame = await _queue.next;
    if (frame.isEmpty || frame.length > maxBytes) {
      throw const FormatException('Invalid Concord frame length');
    }
    return frame;
  }

  @override
  Future<void> writeFrame(List<int> body) async {
    if (_closed) {
      throw StateError('Concord transport is closed');
    }
    _server.send(message: body);
  }

  @override
  Future<void> close() async {
    if (_closed) {
      return;
    }
    _closed = true;
    try {
      await _server.close();
    } finally {
      await _events.cancel();
      await _queue.cancel(immediate: true);
      if (!_incoming.isClosed) {
        unawaited(_incoming.close());
      }
    }
  }
}

final class _Session {
  final ConcordRpcClient client;
  final Directory home;
  final CoreProcessLease lease;
  final Future<int> exitCode;
  Future<void>? _closing;

  _Session(
    ConcordFrameTransport transport,
    this.home,
    this.lease,
    this.exitCode,
  ) : client = ConcordRpcClient(transport);

  Future<void> close() => _closing ??= _close();

  Future<void> _close() async {
    try {
      await client.close();
    } finally {
      await _release(home, lease);
    }
  }

  Future<void> connect(String token) async {
    await client.authenticate(token);
    if ((await hello())['protocol'] != 1) {
      throw const FormatException('Unsupported Concord protocol');
    }
    await _call('core.init', {'home': home.path});
  }

  Future<Map<String, Object?>> hello() => _call('core.hello', {
    'protocol': {'min': 1, 'max': 1},
    'client': {'name': 'Myntra', 'version': 'developer'},
  }).timeout(_timeout);

  Future<({List<String> nodes, String selected})> group() async {
    final result = await _call('proxy.groups', {}).timeout(_timeout);
    final group = (result['groups'] as List).singleWhere(
      (item) => item['name'] == _selector,
    );
    return (
      nodes: List<String>.unmodifiable(group['all'] as List),
      selected: group['now'] as String,
    );
  }

  Future<String?> validate(String path) async {
    final result = await _call('config.validate', {
      'profile': {'path': path},
    });
    final issues = result['issues'] as List;
    return issues.isEmpty
        ? null
        : issues.map((issue) => issue['message'] as String).join('\n');
  }

  Future<List<List<Map<String, dynamic>>>> decodeShareLinks(
    List<String> links,
  ) async {
    final result = await _call('convert.decodeLinks', {
      'lines': links,
    }).timeout(_timeout);
    return normalizeConcordLinks(links, result['results'] as List);
  }

  Future<void> apply(String path) async {
    await _call('config.apply', {
      'source': {
        'whole': {'path': path},
      },
    }).timeout(_timeout);
  }

  Future<void> command(String method) async {
    await _call(method, {}).timeout(_timeout);
  }

  Future<Map<String, Object?>> _call(
    String method,
    Map<String, Object?> params,
  ) => client.call(method, params, _timeout);
}

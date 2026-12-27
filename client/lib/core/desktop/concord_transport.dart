import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:fl_clash/common/app_localizations.dart';
import 'package:fl_clash/common/constant.dart';
import 'package:rust_api/rust_api.dart';

import '../method.dart';
import 'helper_client.dart';
import 'ipc_auth.dart';
import 'launcher.dart';
import 'model.dart';
import 'process_probe.dart';
import 'transport.dart';

const concordTimeout = Duration(seconds: 10);
const concordMaxRequest = 64 << 20;
const concordMaxReply = 16 << 20;

final class ConcordTransport implements DesktopCoreTransport {
  final IpcServerBinder _bind;
  final String Function() _addressFactory;
  final Duration _handshakeTimeout;
  final _events = StreamController<DesktopTransportEvent>.broadcast(sync: true);
  final _frames = StreamController<Uint8List>.broadcast(sync: true);

  DesktopTransportState _state = DesktopTransportState.idle;
  ({IpcServer server, StreamSubscription<IpcEvent> events})? _listener;
  String? _address;
  TransportConnected? _connection;
  TransportFailed? _failure;
  Future<void>? _opening;
  Future<void>? _closing;
  Future<void>? _serverDropped;
  String? _token;
  IpcHandshake? _handshake;
  int? _peerPid;
  bool _peerAttached = false;
  Timer? _handshakeTimer;
  int _generation = 0;
  int _bindAttempt = 0;

  ConcordTransport({
    IpcServerBinder? bind,
    String Function()? addressFactory,
    Duration handshakeTimeout = concordTimeout,
  }) : _bind = bind ?? _bindIpcServer,
       _addressFactory = addressFactory ?? freshConcordIpcAddress,
       _handshakeTimeout = handshakeTimeout;

  static Future<IpcServer> _bindIpcServer(String address) {
    return IpcServer.bind(address: address);
  }

  @override
  TransportConnected? get connection => _connection;

  @override
  String get address {
    final address = _address;
    if (address == null) {
      throw StateError('Concord transport is not open');
    }
    return address;
  }

  @override
  DesktopTransportState get state => _state;

  @override
  Stream<DesktopTransportEvent> get events => _events.stream;

  @override
  Stream<Uint8List> get frames => _frames.stream;

  @override
  Future<void> open() {
    return switch (_state) {
      DesktopTransportState.closed => Future.error(
        StateError('Concord transport is closed'),
      ),
      DesktopTransportState.ready ||
      DesktopTransportState.connected => Future.value(),
      DesktopTransportState.starting => _opening!,
      DesktopTransportState.idle ||
      DesktopTransportState.failed => _opening = _open(),
    };
  }

  Future<void> _open() async {
    final attempt = ++_bindAttempt;
    void checkStillWanted() {
      if (attempt != _bindAttempt) {
        throw StateError('Concord transport stopped listening while binding');
      }
    }

    _state = DesktopTransportState.starting;
    _failure = null;
    try {
      await (_serverDropped ?? Future<void>.value());
      checkStillWanted();
      final address = _addressFactory();
      final server = await _bind(address);
      if (attempt != _bindAttempt) {
        await server.close();
      }
      checkStillWanted();
      _address = address;
      _listener = (server: server, events: _listen(server));
      _state = DesktopTransportState.ready;
      _events.add(const TransportReady());
    } catch (error, stackTrace) {
      if (attempt == _bindAttempt) {
        _fail(error, stackTrace);
      }
      rethrow;
    }
  }

  StreamSubscription<IpcEvent> _listen(IpcServer server) {
    bool inUse() => identical(server, _listener?.server);
    return server.events().listen(
      (event) {
        if (inUse()) {
          _handleEvent(server, event);
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        if (inUse()) {
          _fail(error, stackTrace);
        }
      },
      onDone: () {
        if (inUse()) {
          _fail(
            StateError('Concord IPC server stopped unexpectedly'),
            StackTrace.current,
          );
        }
      },
    );
  }

  void _handleEvent(IpcServer server, IpcEvent event) {
    switch (event.kind) {
      case IpcEventKind.connected:
        _onPeerConnected(server, event.pid);
      case IpcEventKind.message:
        _onPeerMessage(server, event.payload);
      case IpcEventKind.disconnected:
        final error = event.error;
        _onPeerDisconnected(
          error == null ? null : StateError('IPC error: $error'),
        );
      case IpcEventKind.failed:
        _fail(StateError('IPC error: ${event.error}'), StackTrace.current);
    }
  }

  void arm(String token) {
    _clearHandshake();
    _token = token;
  }

  @override
  void armExpectedPeerPid() {
    _listener?.server.expectPeerPidPending();
  }

  @override
  void setExpectedPeerPid(int? pid) {
    _listener?.server.setExpectedPid(pid: pid);
  }

  void _onPeerConnected(IpcServer server, int? pid) {
    final token = _token;
    if (token == null ||
        _peerAttached ||
        _state == DesktopTransportState.closed) {
      _fail(
        const IpcAuthException('Concord transport is not armed'),
        StackTrace.current,
      );
      return;
    }
    _peerAttached = true;
    _peerPid = pid;
    _handshake = IpcHandshake(token);
    _handshakeTimer?.cancel();
    _handshakeTimer = Timer(_handshakeTimeout, () {
      if (identical(server, _listener?.server) && _handshake != null) {
        _fail(
          TimeoutException('Concord handshake timed out', _handshakeTimeout),
          StackTrace.current,
        );
      }
    });
  }

  void _onPeerMessage(IpcServer server, Uint8List payload) {
    final handshake = _handshake;
    if (handshake != null) {
      try {
        final reply = handshake.receive(payload);
        if (reply != null) {
          server.send(message: reply);
          return;
        }
      } catch (error, stackTrace) {
        _fail(error, stackTrace);
        return;
      }
      _clearHandshake();
      _token = null;
      final connected = TransportConnected(
        pid: _peerPid,
        generation: ++_generation,
      );
      _connection = connected;
      _state = DesktopTransportState.connected;
      _events.add(connected);
      return;
    }
    if (_connection == null) {
      _fail(
        const IpcAuthException('Received frame before authentication'),
        StackTrace.current,
      );
      return;
    }
    if (payload.isEmpty || payload.length > concordMaxReply) {
      _dropPeerWithError(const FormatException('Invalid Concord frame length'));
      return;
    }
    _frames.add(payload);
  }

  void _onPeerDisconnected(Object? error) {
    final connected = _connection;
    _clearHandshake();
    _peerAttached = false;
    _peerPid = null;
    if (connected == null) {
      return;
    }
    _connection = null;
    _state = DesktopTransportState.ready;
    _events.add(TransportDisconnected(connected.generation, error: error));
  }

  void _clearHandshake() {
    _handshakeTimer?.cancel();
    _handshakeTimer = null;
    _handshake = null;
  }

  void _fail(Object error, StackTrace stackTrace) {
    if (_state == DesktopTransportState.failed ||
        _state == DesktopTransportState.closed) {
      return;
    }
    _clearHandshake();
    _token = null;
    _peerAttached = false;
    _peerPid = null;
    _connection = null;
    _address = null;
    final failure = TransportFailed(error, stackTrace);
    _failure = failure;
    _state = DesktopTransportState.failed;
    _dropServer().ignore();
    _events.add(failure);
  }

  Future<void> _dropServer() {
    final listener = _listener;
    _listener = null;
    if (listener == null) {
      return _serverDropped ?? Future<void>.value();
    }
    final prior = _serverDropped;
    final dropping = (prior ?? Future<void>.value()).then((_) async {
      try {
        await listener.server.close();
      } finally {
        await listener.events.cancel();
      }
    });
    late final Future<void> settled;
    settled = dropping.then((_) {}, onError: (Object _) {}).whenComplete(() {
      if (identical(_serverDropped, settled)) {
        _serverDropped = null;
      }
    });
    _serverDropped = settled;
    return dropping;
  }

  void dropPeer() => _dropPeerWithError(null);

  void _dropPeerWithError(Object? error) {
    _clearHandshake();
    _token = null;
    _peerAttached = false;
    _peerPid = null;
    final connected = _connection;
    _connection = null;
    if (_state != DesktopTransportState.closed) {
      _bindAttempt++;
      _address = null;
      _state = DesktopTransportState.idle;
      _failure = null;
    }
    _dropServer().ignore();
    if (connected != null) {
      _events.add(TransportDisconnected(connected.generation, error: error));
    }
  }

  @override
  Future<void> reset() async {
    if (_state == DesktopTransportState.closed) {
      throw StateError('Concord transport is closed');
    }
    final binding = _state == DesktopTransportState.starting ? _opening : null;
    dropPeer();
    await binding?.then((_) {}, onError: (Object _) {});
    if (_serverDropped case final dropping?) {
      await dropping;
    }
  }

  @override
  Future<TransportConnected> waitUntilConnected(Duration timeout) {
    if (_connection case final connected?) {
      return Future.value(connected);
    }
    if (_failure case TransportFailed(:final error, :final stackTrace)) {
      return Future.error(error, stackTrace);
    }
    if (_state == DesktopTransportState.closed) {
      return Future.error(StateError('Concord transport is closed'));
    }
    return events
        .firstWhere(
          (event) => event is TransportConnected || event is TransportFailed,
        )
        .then<TransportConnected>((event) {
          if (event case TransportConnected()) {
            return event;
          }
          final failure = event as TransportFailed;
          Error.throwWithStackTrace(failure.error, failure.stackTrace);
        })
        .timeout(timeout);
  }

  @override
  void send(List<int> frame) {
    final server = _listener?.server;
    if (_connection == null || server == null) {
      throw StateError('Concord is not connected');
    }
    server.send(message: frame);
  }

  @override
  Future<void> close() => _closing ??= _close();

  Future<void> _close() async {
    _bindAttempt++;
    _clearHandshake();
    _token = null;
    _peerAttached = false;
    _peerPid = null;
    _connection = null;
    _address = null;
    _state = DesktopTransportState.closed;
    try {
      await _dropServer();
    } finally {
      await _frames.close();
      await _events.close();
    }
  }
}

final class ConcordLauncher
    implements CoreProcessLauncher, DesktopCoreLauncherResolver {
  final String executable;
  final ConcordTransport transport;
  final HelperClient? helper;

  /// Whether a run's block stands, which no Core gets past but the Helper's.
  final bool Function()? held;

  const ConcordLauncher(
    this.executable,
    this.transport, {
    this.helper,
    this.held,
  });

  /// An installer takes the Helper away first, and a Core started past it would
  /// keep its own file from being replaced.
  @override
  Future<CoreProcessLauncher> resolve() async {
    final helper = this.helper;
    if (helper == null) return this;
    final ready = await helper.readiness() == HelperReadiness.ready;
    final byHelper = ConcordHelperLauncher(HelperLauncher(helper), transport);
    if (!(held?.call() ?? false)) {
      return ready
          ? FallbackCoreLauncher(primary: byHelper, fallback: this)
          : this;
    }
    if (ready) return byHelper;
    throw CoreMethodException(
      code: 'helper_gone',
      message: currentAppLocalizations.reconnectNeedsAdmin,
    );
  }

  @override
  Future<CoreProcessLease> start({
    required String sessionId,
    required String address,
  }) async {
    transport.arm(sessionId);
    final process = await Process.start(executable, [address]);
    unawaited(process.stdout.drain<void>());
    unawaited(process.stderr.drain<void>());
    process.stdin.writeln(sessionId);
    process.stdin.close().ignore();
    return ConcordProcessLease._(
      transport,
      process,
      DirectCoreLease(sessionId: sessionId, process: process),
    );
  }
}

final class ConcordProcessLease implements CoreProcessLease {
  final ConcordTransport _transport;
  final Process _process;
  final CoreProcessLease _lease;

  const ConcordProcessLease._(this._transport, this._process, this._lease);

  Future<int> get exitCode => _process.exitCode;

  @override
  String get sessionId => _lease.sessionId;

  @override
  int get pid => _lease.pid;

  @override
  CoreProcessOwner get owner => _lease.owner;

  @override
  Future<CoreProcessStopResult> stop(Duration timeout) async {
    _transport.dropPeer();
    try {
      await _process.exitCode.timeout(const Duration(seconds: 1));
      return const CoreProcessStopResult(stopped: true, exitConfirmed: true);
    } on TimeoutException {
      return _lease.stop(timeout);
    }
  }
}

/// The Helper's copy of the Core runs as root, which its TUN takes.
final class ConcordHelperLauncher implements CoreProcessLauncher {
  final CoreProcessLauncher _helper;
  final ConcordTransport _transport;

  const ConcordHelperLauncher(this._helper, this._transport);

  @override
  Future<CoreProcessLease> start({
    required String sessionId,
    required String address,
  }) async {
    _transport.arm(sessionId);
    return ConcordHelperLease(
      await _helper.start(sessionId: sessionId, address: address),
      _transport.dropPeer,
    );
  }
}

/// The Core takes its routes and DNS back once its app hangs up; the Helper
/// would only kill it.
final class ConcordHelperLease implements CoreProcessLease {
  final CoreProcessLease _lease;
  final void Function() _hangUp;
  final ProcessLivenessProbe _isAlive;

  const ConcordHelperLease(
    this._lease,
    this._hangUp, {
    ProcessLivenessProbe isAlive = isProcessAlive,
  }) : _isAlive = isAlive;

  @override
  String get sessionId => _lease.sessionId;

  @override
  int get pid => _lease.pid;

  @override
  CoreProcessOwner get owner => _lease.owner;

  @override
  Future<CoreProcessStopResult> stop(Duration timeout) async {
    _hangUp();
    final waited = Stopwatch()..start();
    while (waited.elapsed < const Duration(seconds: 1) && await _isAlive(pid)) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    return _lease.stop(timeout);
  }
}

import 'dart:async';
import 'dart:io';

import 'package:fl_clash/common/constant.dart';
import 'package:fl_clash/core/desktop/concord_transport.dart';
import 'package:fl_clash/core/desktop/ipc_auth.dart';
import 'package:fl_clash/core/desktop/transport.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:rust_api/rust_api.dart';

import 'fakes.dart';
import 'ipc_peer.dart';

const _token = 'transport-test-token';
const _timeout = Duration(seconds: 3);

void main() {
  test('Concord IPC address helpers match the Helper allowlist format', () {
    final firstPipe = freshConcordPipeName();
    final secondPipe = freshConcordPipeName();
    expect(firstPipe, startsWith(concordWindowsPipePrefix));
    expect(
      firstPipe.substring(concordWindowsPipePrefix.length),
      matches(RegExp(r'^[0-9a-f]{32}$')),
    );
    expect(secondPipe, isNot(firstPipe));

    if (!Platform.isWindows) {
      final firstSocket = freshConcordUnixSocketPath();
      final secondSocket = freshConcordUnixSocketPath();
      expect(p.isAbsolute(firstSocket), isTrue);
      expect(
        p.basename(firstSocket),
        matches(RegExp(r'^MyntraSocket_[0-9a-f]{32}\.sock$')),
      );
      expect(secondSocket, isNot(firstSocket));
    }
  });

  group('ConcordTransport', () {
    late List<FakeIpcServer> servers;
    late List<String> boundAddresses;
    late int nextAddress;
    late ConcordTransport transport;

    setUp(() {
      servers = [];
      boundAddresses = [];
      nextAddress = 0;
      transport = ConcordTransport(
        addressFactory: () => 'concord-ipc-${++nextAddress}',
        bind: (address) async {
          boundAddresses.add(address);
          final server = FakeIpcServer();
          servers.add(server);
          return server;
        },
      );
    });

    tearDown(() => transport.close());

    test(
      'authenticates the peer over IpcServer frames and preserves peer PID',
      () async {
        expect(transport.state, DesktopTransportState.idle);
        expect(() => transport.address, throwsStateError);

        final ready = transport.events.first;
        await transport.open();
        expect(await ready, isA<TransportReady>());
        expect(transport.state, DesktopTransportState.ready);
        expect(() => transport.send([1]), throwsStateError);
        expect(boundAddresses, ['concord-ipc-1']);

        final address = transport.address;
        await transport.open();
        expect(transport.address, address);
        expect(boundAddresses, hasLength(1));

        transport.armExpectedPeerPid();
        transport.setExpectedPeerPid(4242);
        expect(servers.single.expectPeerPidPendingCount, 1);
        expect(servers.single.expectedPids, [4242]);

        transport.arm(_token);
        final server = servers.single;
        final peer = CoreHandshakePeer(_token);
        final connected = transport.waitUntilConnected(_timeout);

        server.connect(4242);
        expect(transport.connection, isNull);
        expect(transport.state, DesktopTransportState.ready);

        server.message(peer.opening());
        await pumpEventQueue();
        expect(server.sent, hasLength(1));
        expect(transport.connection, isNull);

        server.message(peer.answer(server.sent.single));
        final connection = await connected;
        expect(connection.generation, 1);
        expect(connection.pid, 4242);
        expect(transport.state, DesktopTransportState.connected);
        expect((await transport.waitUntilConnected(_timeout)).generation, 1);

        final next = transport.frames.first;
        server.message([1, 2, 3]);
        expect(await next.timeout(_timeout), [1, 2, 3]);

        transport.send([4, 5]);
        expect(server.sent.last, [4, 5]);

        final disconnected = transport.events.first;
        server.disconnect();
        final disconnectEvent =
            await disconnected.timeout(_timeout) as TransportDisconnected;
        expect(disconnectEvent.generation, 1);
        expect(disconnectEvent.error, isNull);
        expect(transport.connection, isNull);
        expect(transport.state, DesktopTransportState.ready);

        await transport.reset();
        expect(transport.state, DesktopTransportState.idle);
        expect(server.closeCount, 1);

        await transport.open();
        expect(transport.address, 'concord-ipc-2');
        expect(boundAddresses, ['concord-ipc-1', 'concord-ipc-2']);
      },
    );

    test('rejects an unarmed peer before delivering any frames', () async {
      await transport.open();
      final frames = <List<int>>[];
      final sub = transport.frames.listen(frames.add);
      addTearDown(sub.cancel);

      final failure = transport.events.where((e) => e is TransportFailed).first;
      servers.single.connect(101);
      servers.single.message([1, 2, 3]);

      final event = await failure.timeout(_timeout) as TransportFailed;
      await pumpEventQueue();
      expect(event.error, isA<IpcAuthException>());
      expect(transport.connection, isNull);
      expect(transport.state, DesktopTransportState.failed);
      expect(servers.single.closeCount, 1);
      expect(frames, isEmpty);

      await transport.open();
      expect(transport.state, DesktopTransportState.ready);
      expect(transport.address, 'concord-ipc-2');
    });

    test('rejects malformed handshake frames and wrong proofs', () async {
      await transport.open();
      transport.arm(_token);
      final malformedFailure = transport.events
          .where((e) => e is TransportFailed)
          .first;
      servers.single.connect(101);
      servers.single.message([]);

      final malformed =
          await malformedFailure.timeout(_timeout) as TransportFailed;
      await pumpEventQueue();
      expect(malformed.error, isA<IpcAuthException>());
      expect(transport.connection, isNull);
      expect(servers.single.closeCount, 1);

      await transport.open();
      transport.arm(_token);
      final badProofFailure = transport.events
          .where((e) => e is TransportFailed)
          .first;
      final server = servers.last;
      final peer = CoreHandshakePeer('wrong-token');
      server.connect(202);
      server.message(peer.opening());
      await pumpEventQueue();
      expect(server.sent, hasLength(1));
      server.message(List<int>.filled(32, 0xaa));

      final badProof =
          await badProofFailure.timeout(_timeout) as TransportFailed;
      await pumpEventQueue();
      expect(badProof.error, isA<IpcAuthException>());
      expect(transport.connection, isNull);
      expect(server.closeCount, 1);
    });

    test('fails handshake on timeout', () async {
      final quick = ConcordTransport(
        addressFactory: () => 'concord-timeout',
        handshakeTimeout: const Duration(milliseconds: 20),
        bind: (_) async {
          final server = FakeIpcServer();
          servers.add(server);
          return server;
        },
      );
      addTearDown(quick.close);

      await quick.open();
      quick.arm(_token);
      final pending = quick.waitUntilConnected(_timeout);
      servers.single.connect(303);

      await expectLater(pending, throwsA(isA<TimeoutException>()));
      await pumpEventQueue();
      expect(servers.single.closeCount, 1);
      expect(quick.state, DesktopTransportState.failed);
    });

    test(
      'dropPeer closes the server so the next open binds a fresh address',
      () async {
        await transport.open();
        transport.arm(_token);
        final server = servers.single;
        final peer = CoreHandshakePeer(_token);
        server.connect(4242);
        server.message(peer.opening());
        await pumpEventQueue();
        server.message(peer.answer(server.sent.single));
        await pumpEventQueue();
        expect(transport.state, DesktopTransportState.connected);

        final disconnected = transport.events
            .where((e) => e is TransportDisconnected)
            .first;
        transport.dropPeer();
        expect((await disconnected as TransportDisconnected).generation, 1);
        expect(transport.state, DesktopTransportState.idle);
        await pumpEventQueue();
        expect(server.closeCount, 1);

        await transport.open();
        expect(transport.address, 'concord-ipc-2');
        expect(transport.state, DesktopTransportState.ready);
      },
    );

    test(
      'reset while binding discards and closes the arriving server',
      () async {
        final binding = Completer<void>();
        final bound = Completer<IpcServer>();
        final server = FakeIpcServer();
        final slow = ConcordTransport(
          addressFactory: () => 'concord-slow',
          bind: (_) {
            binding.complete();
            return bound.future;
          },
        );
        addTearDown(slow.close);

        final open = slow.open();
        final rejected = expectLater(open, throwsStateError);
        await binding.future;

        final reset = slow.reset();
        bound.complete(server);
        await reset;

        await rejected;
        expect(server.closeCount, 1);
        expect(slow.state, DesktopTransportState.idle);
      },
    );
  });
}

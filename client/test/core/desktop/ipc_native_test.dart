@TestOn('!windows')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:async/async.dart';
import 'package:fl_clash/core/desktop/concord_transport.dart';
import 'package:fl_clash/core/desktop/transport.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../plugins/code_forge/support.dart' show initEditorNative;
import 'ipc_peer.dart';

const _wait = Duration(seconds: 5);

Uint8List _frameBytes(List<int> bytes) {
  final header = ByteData(4)..setUint32(0, bytes.length, Endian.little);
  return Uint8List.fromList([...header.buffer.asUint8List(), ...bytes]);
}

Uint8List _frame(String payload) => _frameBytes(utf8.encode(payload));

Future<Uint8List> _readFrame(ChunkedStreamReader<int> reader) async {
  final header = await reader.readBytes(4).timeout(_wait);
  final size = ByteData.sublistView(header).getUint32(0, Endian.little);
  return reader.readBytes(size).timeout(_wait);
}

void main() {
  late Directory directory;
  late String address;
  late IpcCoreTransport transport;

  setUpAll(initEditorNative);

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('ipc');
    address = '${directory.path}/core.sock';
    transport = IpcCoreTransport(address: address);
  });

  tearDown(() async {
    await transport.close();
    await directory.delete(recursive: true);
  });

  Future<Socket> connect() {
    return Socket.connect(
      InternetAddress(address, type: InternetAddressType.unix),
      0,
    );
  }

  test('a socket peer exchanges frames with the transport', () async {
    await transport.open();
    expect(
      FileSystemEntity.typeSync(address),
      FileSystemEntityType.unixDomainSock,
    );

    final connected = transport.waitUntilConnected(_wait);
    final peer = await connect();
    final received = StreamIterator(peer);
    expect((await connected).generation, 1);

    final incoming = transport.frames.first.timeout(_wait);
    peer.add(_frame('ping'));
    expect(utf8.decode(await incoming), 'ping');

    transport.send(utf8.encode('pong'));
    expect(await received.moveNext().timeout(_wait), isTrue);
    expect(received.current, _frame('pong'));

    final disconnected = transport.events
        .where((event) => event is TransportDisconnected)
        .cast<TransportDisconnected>()
        .first
        .timeout(_wait);
    await received.cancel();
    peer.destroy();
    expect((await disconnected).generation, 1);
    expect(transport.state, DesktopTransportState.ready);

    await transport.close();
    expect(FileSystemEntity.typeSync(address), FileSystemEntityType.notFound);
  });

  test('sending without a peer is refused', () async {
    await transport.open();

    expect(
      () => transport.send(utf8.encode('early')),
      throwsA(contains('not connected')),
    );
  });

  test('an address that cannot be bound fails the transport', () async {
    final unbindable = IpcCoreTransport(
      address: '${directory.path}/missing/core.sock',
    );

    await expectLater(unbindable.open(), throwsA(anything));

    expect(unbindable.state, DesktopTransportState.failed);
    await unbindable.close();
  });

  test('rejects an unauthorized peer PID before emitting Connected', () async {
    await transport.open();
    final events = <DesktopTransportEvent>[];
    final sub = transport.events.listen(events.add);
    addTearDown(sub.cancel);

    transport.setExpectedPeerPid(pid + 1);
    final unauthorized = await connect();
    expect(await unauthorized.toList().timeout(_wait), isEmpty);
    await unauthorized.close();
    expect(events.whereType<TransportConnected>(), isEmpty);
    expect(transport.connection, isNull);

    transport.setExpectedPeerPid(pid);
    final connected = transport.waitUntilConnected(_wait);
    final authorized = await connect();
    addTearDown(authorized.destroy);
    final event = await connected;
    expect(event.pid, pid);
    expect(event.generation, 1);
  });

  test('holds a pending peer until the matching PID is set', () async {
    await transport.open();
    transport.armExpectedPeerPid();

    final peer = await connect();
    addTearDown(peer.destroy);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(transport.connection, isNull);

    final connected = transport.waitUntilConnected(_wait);
    transport.setExpectedPeerPid(pid);
    final event = await connected;
    expect(event.pid, pid);

    final incoming = transport.frames.first.timeout(_wait);
    peer.add(_frame('authorized'));
    expect(utf8.decode(await incoming), 'authorized');
  });

  test('drops a pending peer when the set PID does not match', () async {
    await transport.open();
    final events = <DesktopTransportEvent>[];
    final sub = transport.events.listen(events.add);
    addTearDown(sub.cancel);

    transport.armExpectedPeerPid();
    final peer = await connect();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(transport.connection, isNull);

    transport.setExpectedPeerPid(pid + 1);
    expect(await peer.toList().timeout(_wait), isEmpty);
    await peer.close();
    expect(events.whereType<TransportConnected>(), isEmpty);
    expect(transport.connection, isNull);
  });

  test(
    'ConcordTransport authenticates a real Unix socket peer with PID gating',
    () async {
      final concordAddress = '${directory.path}/concord.sock';
      final concord = ConcordTransport(addressFactory: () => concordAddress);
      addTearDown(concord.close);

      await concord.open();
      expect(
        FileSystemEntity.typeSync(concordAddress),
        FileSystemEntityType.unixDomainSock,
      );
      concord.armExpectedPeerPid();
      concord.arm('native-concord-token');

      final socket = await Socket.connect(
        InternetAddress(concordAddress, type: InternetAddressType.unix),
        0,
      );
      addTearDown(socket.destroy);
      final reader = ChunkedStreamReader(socket);
      addTearDown(reader.cancel);

      concord.setExpectedPeerPid(pid);
      final peer = CoreHandshakePeer('native-concord-token');
      final connected = concord.waitUntilConnected(_wait);
      socket.add(_frameBytes(peer.opening()));
      socket.add(_frameBytes(peer.answer(await _readFrame(reader))));

      final event = await connected;
      expect(event.pid, pid);
      expect(event.generation, 1);

      final next = concord.frames.first.timeout(_wait);
      socket.add(_frame('hello'));
      expect(utf8.decode(await next), 'hello');

      concord.send(utf8.encode('world'));
      expect(utf8.decode(await _readFrame(reader)), 'world');
    },
  );
}

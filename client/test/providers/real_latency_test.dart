import 'dart:async';
import 'dart:convert';

import 'package:fl_clash/common/panel.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/common/panel_pairing_issue.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/real_latency.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_panel.dart';
import '../helpers/preferences.dart';

PanelServer _server(String name) => PanelServer(
  id: name.toLowerCase(),
  name: name,
  url: 'https://${name.toLowerCase()}.example.com',
  fingerprint: fakePanelCertificate,
);

final _tokyo = _server('Tokyo');
final _seoul = _server('Seoul');
final _osaka = _server('Osaka');

const _method = '2022-blake3-aes-128-gcm';

PanelExit _exitTo(
  String host, {
  int id = 1,
  int port = 8388,
  String protocol = 'shadowsocks',
  String method = _method,
  int? nextId,
  bool? sendRtt = false,
}) => PanelExit(
  id: id,
  name: 'To $host',
  region: 'jp',
  nextId: nextId,
  summary: PanelExitSummary(
    protocol: protocol,
    host: host,
    port: port,
    method: method,
  ),
  sockopt: PanelSockopt(tcpFastOpen: true, congestion: 'bbr', sendRtt: sendRtt),
);

PanelLine _line({
  int id = 7,
  int port = 8388,
  String method = _method,
  bool enabled = true,
  bool? matchRtt = false,
}) => PanelLine(
  id: id,
  name: 'SS',
  protocol: PanelProtocols.shadowsocks,
  port: port,
  enabled: enabled,
  host: 'line.example.com',
  shadowsocks: PanelShadowsocks(method: method, matchRtt: matchRtt),
);

const _able = PanelEngine(
  running: true,
  binaryFound: true,
  rtt: PanelRtt(xray: true, caddy: true),
);

const _lost = PanelSshException(PanelSshIssue.connection);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakePanels panels;
  late ProviderContainer container;

  setUp(() {
    panels = FakePanels()
      ..engine = _able
      ..lineLists['Osaka'] = [_line()]
      ..exitLists['Tokyo'] = [_exitTo('osaka.example.com')];
  });

  Future<void> open({
    List<PanelServer>? servers,
    Future<void> Function() settle = pumpEventQueue,
  }) async {
    final paired = servers ?? [_tokyo, _osaka];
    await mockPreferences({'panel_servers': json.encode(paired)});
    final store = FakeSecretStore()
      ..secrets.addAll({
        for (final server in paired) server.id: fakePanelToken,
      });
    container = ProviderContainer(overrides: panels.overrides(store));
    addTearDown(container.dispose);
    container.listen(realLatencyProvider, (_, _) {});
    await container.read(panelServersProvider.notifier).ensureLoaded();
    await settle();
  }

  RealLatency latency() => container.read(realLatencyProvider);

  List<RealLatencyState> states() => [
    for (final pair in latency().pairs) pair.state,
  ];

  Future<List<RealLatencyFailure>> turn({required bool on}) => container
      .read(realLatencySwitchProvider.notifier)
      .turn(latency().toTurn(on: on), on: on);

  /// The changes the panels were asked for, in order.
  List<String> changes() => [
    for (final request in panels.requests)
      if (request.contains('update')) request,
  ];

  /// Lets [time] go by, then whatever waited for it answer.
  Future<void> elapse(
    WidgetTester tester, [
    Duration time = Duration.zero,
  ]) async {
    await tester.pump(time);
    for (var i = 0; i < 9; i++) {
      await tester.pump(Duration.zero);
    }
  }

  bool? matchRtt([String server = 'Osaka']) =>
      panels.lineLists[server]!.first.shadowsocks!.matchRtt;

  bool? sendRtt([String server = 'Tokyo']) =>
      panels.exitLists[server]!.first.sockopt.sendRtt;

  test('an exit pairs with the line of the paired server it leads to, however '
      'its host is written', () async {
    panels.exitLists['Tokyo'] = [_exitTo('OSAKA.example.com.')];
    await open();

    final pair = latency().pairs.single;
    expect(pair.relay, _tokyo);
    expect(pair.landing, _osaka);
    expect(pair.line!.id, 7);
    expect(pair.state, RealLatencyState.off);
    expect(latency().isOn, isFalse);
    expect(latency().toRestart(on: true), [_osaka, _tokyo]);
  });

  test('an exit to a server that is not paired says so', () async {
    panels.exitLists['Tokyo'] = [_exitTo('kyoto.example.com')];
    await open();

    expect(states(), [RealLatencyState.unpaired]);
    expect(latency().toTurn(on: true), isEmpty);
    expect(latency().isOn, isFalse);
  });

  test('nothing pairs that could not take it', () async {
    panels
      ..lineLists['Osaka'] = [
        _line(enabled: false),
        _line(id: 8, port: 8389, method: 'aes-256-gcm'),
        const PanelLine(
          id: 9,
          name: 'R',
          protocol: PanelProtocols.reality,
          port: 443,
          enabled: true,
        ),
      ]
      ..exitLists['Tokyo'] = [
        _exitTo('osaka.example.com'),
        _exitTo('osaka.example.com', id: 2, port: 8389),
        _exitTo('osaka.example.com', id: 3, port: 443, protocol: 'vless'),
        _exitTo('osaka.example.com', id: 4, method: 'aes-256-gcm'),
        _exitTo('osaka.example.com', id: 5, port: 443),
        _exitTo('tokyo.example.com', id: 6),
      ];
    await open();

    expect(latency().pairs, isEmpty);
    expect(latency().unread, isEmpty);
  });

  test('an exit before or after another one is left out', () async {
    panels.exitLists['Tokyo'] = [
      _exitTo('osaka.example.com', nextId: 2),
      _exitTo('osaka.example.com', id: 2),
      _exitTo('osaka.example.com', id: 3),
    ];
    await open();

    expect(latency().pairs.map((pair) => pair.exit.id), [3]);
  });

  test('turning on changes the last server, then the relay, and leaves the '
      'rest of both alone', () async {
    await open();

    expect(await turn(on: true), isEmpty);

    expect(changes(), ['Osaka updateLine 7', 'Tokyo updateExit 1']);
    expect(
      panels.bodies['updateLine 7'],
      _line(matchRtt: true).toInput().toJson(),
    );
    expect(panels.bodies['updateExit 1'], {
      'name': 'To osaka.example.com',
      'region': 'jp',
      'sockopt': const PanelSockopt(
        tcpFastOpen: true,
        congestion: 'bbr',
        sendRtt: true,
      ).toJson(),
    });
    expect(states(), [RealLatencyState.on]);
    expect(latency().isOn, isTrue);
    expect(container.read(realLatencySwitchProvider), isNull);
  });

  test('turning off turns both off', () async {
    panels
      ..lineLists['Osaka'] = [_line(matchRtt: true)]
      ..exitLists['Tokyo'] = [_exitTo('osaka.example.com', sendRtt: true)];
    await open();
    expect(latency().isOn, isTrue);

    expect(await turn(on: false), isEmpty);

    expect(changes(), ['Osaka updateLine 7', 'Tokyo updateExit 1']);
    expect(matchRtt(), isFalse);
    expect(sendRtt(), isFalse);
    expect(states(), [RealLatencyState.off]);
  });

  test('a half that is on already is not restarted for the other', () async {
    panels.lineLists['Osaka'] = [_line(matchRtt: true)];
    await open();
    expect(states(), [RealLatencyState.half]);
    expect(latency().isOn, isFalse);
    expect(latency().toRestart(on: true), [_tokyo]);

    expect(await turn(on: true), isEmpty);

    expect(changes(), ['Tokyo updateExit 1']);
    expect(states(), [RealLatencyState.on]);
  });

  test('two relays share the restart of the server they lead to', () async {
    panels.exitLists['Seoul'] = [_exitTo('osaka.example.com', id: 3)];
    await open(servers: [_tokyo, _seoul, _osaka]);

    expect(await turn(on: true), isEmpty);

    expect(changes(), [
      'Osaka updateLine 7',
      'Tokyo updateExit 1',
      'Seoul updateExit 3',
    ]);
    expect(states(), [RealLatencyState.on, RealLatencyState.on]);
  });

  test('a relay that refuses keeps no other from its turn', () async {
    panels
      ..exitLists['Seoul'] = [_exitTo('osaka.example.com', id: 3)]
      ..failures['Tokyo updateExit 1'] = const PanelException(
        status: 403,
        code: 'forbidden',
      );
    await open(servers: [_tokyo, _seoul, _osaka]);

    final failure = (await turn(on: true)).single;

    expect(failure.server, _tokyo);
    expect(failure.error, isA<PanelException>());
    expect(sendRtt(), isFalse);
    expect(sendRtt('Seoul'), isTrue);
    expect(states(), [RealLatencyState.half, RealLatencyState.on]);
    expect(latency().isOn, isFalse);
  });

  test('a relay is left alone when the server it leads to refuses, but is '
      'still turned off', () async {
    panels.failures['Osaka updateLine 7'] = const PanelException(
      status: 403,
      code: 'forbidden',
    );
    await open();

    expect((await turn(on: true)).single.server, _osaka);
    expect(changes(), ['Osaka updateLine 7']);

    panels
      ..requests.clear()
      ..lineLists['Osaka'] = [_line(matchRtt: true)]
      ..exitLists['Tokyo'] = [_exitTo('osaka.example.com', sendRtt: true)];
    container
      ..invalidate(panelLineListProvider(_osaka.id))
      ..invalidate(panelApiProvider(_tokyo.id));
    await pumpEventQueue();

    expect((await turn(on: false)).single.server, _osaka);
    expect(changes(), ['Osaka updateLine 7', 'Tokyo updateExit 1']);
    expect(sendRtt(), isFalse);
  });

  testWidgets('a change whose answer got lost counts once the server says it '
      'is made, and is not made twice', (tester) async {
    panels.answersLost.addAll({'updateLine': _lost, 'updateExit': _lost});
    await open(settle: () => elapse(tester));

    final turned = turn(on: true);
    await elapse(tester);
    expect(container.read(realLatencySwitchProvider)?.server, _osaka);
    await elapse(tester, panelReconnectDelays.first);
    expect(container.read(realLatencySwitchProvider)?.server, _tokyo);
    await elapse(tester, panelReconnectDelays.first);

    expect(await turned, isEmpty);
    expect(changes(), ['Osaka updateLine 7', 'Tokyo updateExit 1']);
    expect(states(), [RealLatencyState.on]);
  });

  testWidgets('a change that never arrived is made once the server is back', (
    tester,
  ) async {
    panels.changeFailures['updateLine'] = _lost;
    await open(settle: () => elapse(tester));

    final turned = turn(on: true);
    await elapse(tester);
    await elapse(tester, panelReconnectDelays.first);

    expect(await turned, isEmpty);
    expect(changes(), [
      'Osaka updateLine 7',
      'Osaka updateLine 7',
      'Tokyo updateExit 1',
    ]);
    expect(states(), [RealLatencyState.on]);
  });

  testWidgets('it is over once both servers are back and tell how it went', (
    tester,
  ) async {
    await open(settle: () => elapse(tester));
    panels
      ..failures['Osaka status'] = _lost
      ..engine = _able.copyWith(
        rtt: const PanelRtt(xray: true, problem: 'unsupported'),
      );

    final turned = turn(on: true);
    await elapse(tester);
    expect(changes(), ['Osaka updateLine 7', 'Tokyo updateExit 1']);
    expect(container.read(realLatencySwitchProvider), (on: true, server: null));
    panels.failures.clear();
    await elapse(tester, panelReconnectDelays.first);

    expect(await turned, isEmpty);
    expect(container.read(realLatencySwitchProvider), isNull);
    final pair = latency().pairs.single;
    expect(pair.state, RealLatencyState.on);
    expect(pair.landingEngine!.rtt!.problem, 'unsupported');
    expect(pair.relayEngine!.rtt!.caddy, isFalse);
  });

  testWidgets('a server that stays away is given up, and its pair stays in '
      'view as out of reach', (tester) async {
    await open(settle: () => elapse(tester));
    final turned = turn(on: true);
    panels.failures['Osaka'] = _lost;
    await elapse(tester);
    for (final delay in panelReconnectDelays) {
      expect(container.read(realLatencySwitchProvider)?.server, _osaka);
      await elapse(tester, delay);
    }

    final failure = (await turned).single;
    expect(failure, (server: _osaka, error: _lost));
    expect(changes(), isEmpty);
    expect(states(), [RealLatencyState.unreachable]);
    expect(latency().pairs.single.failure, (server: _osaka, error: _lost));
  });

  test('a panel that knows no such switch is never asked to turn it', () async {
    panels
      ..lineLists['Osaka'] = [_line(matchRtt: null)]
      ..engines['Osaka'] = const PanelEngine(running: true, binaryFound: true);
    await open();

    final pair = latency().pairs.single;
    expect(pair.state, RealLatencyState.outdated);
    expect(pair.outdated, [_osaka]);
    expect(latency().toTurn(on: true), isEmpty);
    expect(latency().toTurn(on: false), isEmpty);

    final failures = await container
        .read(realLatencySwitchProvider.notifier)
        .turn([pair], on: true);
    expect(
      failures.single.error,
      isA<PanelException>().having((e) => e.isOutdated, 'isOutdated', isTrue),
    );
    expect(changes(), isEmpty);
  });

  test('an Xray that cannot do it is not turned on, only off', () async {
    panels.engines['Tokyo'] = _able.copyWith(rtt: const PanelRtt());
    await open();
    expect(states(), [RealLatencyState.outdated]);
    expect(latency().toTurn(on: true), isEmpty);

    panels.lineLists['Osaka'] = [_line(matchRtt: true)];
    container.invalidate(panelLineListProvider(_osaka.id));
    await pumpEventQueue();
    expect(states(), [RealLatencyState.half]);
    expect(latency().toTurn(on: true), isEmpty);
    expect(latency().isOn, isTrue);

    expect(await turn(on: false), isEmpty);
    expect(changes(), ['Osaka updateLine 7']);
  });

  test('a second turn does nothing while one runs', () async {
    await open();
    final gate = panels.gates['Osaka updateLine 7'] = Completer<void>();
    final first = turn(on: true);
    await pumpEventQueue();

    expect(await turn(on: true), isEmpty);
    expect(container.read(realLatencySwitchProvider), (
      on: true,
      server: _osaka,
    ));

    gate.complete();
    expect(await first, isEmpty);
    expect(changes(), ['Osaka updateLine 7', 'Tokyo updateExit 1']);
  });

  test('a server whose exits cannot be read is named', () async {
    panels.failures['Osaka exits'] = const PanelException(
      status: 500,
      code: 'internal',
    );
    await open();

    expect(latency().unread, [_osaka]);
    expect(states(), [RealLatencyState.off]);
  });
}

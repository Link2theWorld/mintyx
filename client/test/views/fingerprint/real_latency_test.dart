import 'dart:async';
import 'dart:convert';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/fingerprint.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/views/fingerprint/fingerprint.dart';
import 'package:fl_clash/views/fingerprint/real_latency.dart';
import 'package:fl_clash/views/profiles/add_panel_server.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_identity.dart';
import '../../helpers/fake_panel.dart';
import '../../helpers/preferences.dart';
import '../../helpers/test_app.dart';

PanelServer _server(String name) => PanelServer(
  id: name.toLowerCase(),
  name: name,
  url: 'https://${name.toLowerCase()}.example.com',
  fingerprint: fakePanelCertificate,
);

final _tokyo = _server('Tokyo');
final _osaka = _server('Osaka');
final _kyoto = _server('Kyoto');

const _method = '2022-blake3-aes-128-gcm';

PanelExit _exit({bool? sendRtt = false, String method = _method}) => PanelExit(
  id: 1,
  name: 'Home',
  summary: PanelExitSummary(
    protocol: 'shadowsocks',
    host: 'osaka.example.com',
    port: 8388,
    method: method,
  ),
  sockopt: PanelSockopt(sendRtt: sendRtt),
);

/// The exit of the same relay that leads to Kyoto instead.
PanelExit _otherExit({bool? sendRtt = false}) =>
    _exit(sendRtt: sendRtt).copyWith(
      id: 2,
      name: 'Away',
      summary: const PanelExitSummary(
        protocol: 'shadowsocks',
        host: 'kyoto.example.com',
        port: 8388,
        method: _method,
      ),
    );

PanelLine _line({bool? matchRtt = false}) => PanelLine(
  id: 7,
  name: 'SS',
  protocol: PanelProtocols.shadowsocks,
  port: 8388,
  enabled: true,
  shadowsocks: PanelShadowsocks(method: _method, matchRtt: matchRtt),
);

const _able = PanelEngine(
  running: true,
  binaryFound: true,
  rtt: PanelRtt(xray: true, caddy: true),
);

const _refused = PanelException(
  status: 403,
  code: 'read_only',
  message: 'read only',
);

void main() {
  late FakePanels panels;
  late ValueNotifier<bool> isActive;

  setUp(() {
    panels = FakePanels()..engine = _able;
    isActive = ValueNotifier(true);
    addTearDown(isActive.dispose);
  });

  AppLocalizations l() => currentAppLocalizations;

  void pair({bool? matchRtt = false, bool? sendRtt = false}) {
    panels.lineLists['Osaka'] = [_line(matchRtt: matchRtt)];
    panels.exitLists['Tokyo'] = [_exit(sendRtt: sendRtt)];
  }

  Future<void> open(WidgetTester tester, {List<PanelServer>? servers}) async {
    final paired = servers ?? [_tokyo, _osaka];
    await mockPreferences({'panel_servers': json.encode(paired)});
    final store = FakeSecretStore()
      ..secrets.addAll({
        for (final server in paired) server.id: fakePanelToken,
      });
    tester.view.physicalSize = const Size(1100, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      TestApp(
        locale: const Locale('en'),
        overrides: [
          ...panels.overrides(store),
          isStartProvider.overrideWithValue(false),
          systemVersionProvider.overrideWithValue('Version 99.0'),
          localPortClosedProvider.overrideWithValue(true),
          icuProvider.overrideWithValue(null),
          groupsProvider.overrideWithValue(const []),
          systemIdentityHostProvider.overrideWithValue(FakeIdentityHost()),
        ],
        child: ValueListenableBuilder(
          valueListenable: isActive,
          builder: (_, isActive, child) =>
              PageActivityScope(isActive: isActive, child: child!),
          child: const FingerprintView(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder card(Finder matching) =>
      find.descendant(of: find.byType(RealLatencyCard), matching: matching);

  Finder toggle() => card(find.byType(Switch));

  Switch toggled(WidgetTester tester) => tester.widget<Switch>(toggle());

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  List<String> changes() => [
    for (final request in panels.requests)
      if (request.contains('update')) request,
  ];

  testWidgets('without two servers in a row there is no card', (tester) async {
    panels
      ..lineLists['Osaka'] = [_line()]
      ..exitLists['Tokyo'] = [_exit(method: 'aes-128-gcm')];
    await open(tester);

    expect(find.byType(RealLatencyCard), findsNothing);
  });

  testWidgets('a next server that is not paired is asked for instead', (
    tester,
  ) async {
    pair();
    await open(tester, servers: [_tokyo]);

    expect(card(find.text(l().realLatencyUnpaired('Home'))), findsOneWidget);
    expect(toggle(), findsNothing);
    await tap(tester, card(find.text(l().add)));
    expect(find.byType(AddPanelServerForm), findsOneWidget);
  });

  testWidgets('both servers are turned on once the person agrees', (
    tester,
  ) async {
    pair();
    await open(tester);
    expect(card(find.text(l().realLatencyOff)), findsOneWidget);
    expect(toggled(tester).value, isFalse);

    await tap(tester, toggle());
    final asked = find.textContaining(l().realLatencyMessage('Osaka, Tokyo'));
    expect(asked, findsOneWidget);
    expect(find.textContaining(l().realLatencyPrice), findsOneWidget);
    await tap(tester, find.text(l().cancel));
    expect(changes(), isEmpty);
    expect(toggled(tester).value, isFalse);

    await tap(tester, toggle());
    await tap(tester, find.text(l().turnOn));
    expect(changes(), ['Osaka updateLine 7', 'Tokyo updateExit 1']);
    expect(card(find.text(l().realLatencyOn)), findsOneWidget);
    expect(toggled(tester).value, isTrue);

    await tap(tester, toggle());
    expect(asked, findsOneWidget);
    expect(find.textContaining(l().realLatencyPrice), findsNothing);
    await tap(tester, find.text(l().turnOff));
    expect(changes(), hasLength(4));
    expect(card(find.text(l().realLatencyOff)), findsOneWidget);
  });

  testWidgets('while a server changes it is named and nothing can be turned', (
    tester,
  ) async {
    pair();
    await open(tester);
    final gate = panels.gates['Osaka updateLine 7'] = Completer<void>();
    await tap(tester, toggle());
    await tester.tap(find.text(l().turnOn));
    for (var i = 0; i < 9; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(card(find.text(l().realLatencyChanging('Osaka'))), findsOneWidget);
    expect(toggled(tester).value, isTrue);
    expect(toggled(tester).onChanged, isNull);

    gate.complete();
    await tester.pumpAndSettle();
    expect(card(find.text(l().realLatencyOn)), findsOneWidget);
    expect(toggled(tester).onChanged, isNotNull);
  });

  testWidgets('a server that refuses is named with its reason', (tester) async {
    pair();
    await open(tester);
    panels.failures['Tokyo updateExit 1'] = _refused;
    await tap(tester, toggle());
    await tap(tester, find.text(l().turnOn));

    expect(find.text(l().realLatencyFailed), findsOneWidget);
    expect(find.textContaining('Tokyo\n'), findsOneWidget);
    expect(find.text(l().fingerprintChanged), findsNothing);
    await tap(tester, find.text(l().confirm));
    expect(card(find.text(l().realLatencyHalf)), findsOneWidget);
    expect(toggled(tester).value, isFalse);
  });

  testWidgets('a system that cannot do it is no success', (tester) async {
    pair();
    await open(tester);
    panels.engines['Osaka'] = _able.copyWith(
      rtt: _able.rtt!.copyWith(problem: 'unsupported'),
    );
    await tap(tester, toggle());
    await tap(tester, find.text(l().turnOn));

    expect(find.textContaining('Osaka\n'), findsOneWidget);
    expect(find.text(l().fingerprintChanged), findsNothing);
    await tap(tester, find.text(l().confirm));
    expect(card(find.text(l().realLatencyTrouble)), findsOneWidget);
  });

  testWidgets('a panel without the switch has to be upgraded first', (
    tester,
  ) async {
    pair(matchRtt: null);
    await open(tester);

    expect(card(find.text(l().realLatencyOutdated)), findsOneWidget);
    expect(toggled(tester).onChanged, isNull);
  });

  testWidgets('the rest of the card tells how each pair stands', (
    tester,
  ) async {
    pair(matchRtt: true, sendRtt: true);
    panels.exitLists['Tokyo']!.add(
      _exit().copyWith(
        id: 2,
        name: 'Elsewhere',
        summary: const PanelExitSummary(
          protocol: 'shadowsocks',
          host: 'elsewhere.example.com',
          port: 8388,
          method: _method,
        ),
      ),
    );
    await open(tester);
    expect(card(find.text(l().realLatencyOn)), findsOneWidget);
    panels.engines['Tokyo'] = _able.copyWith(rtt: const PanelRtt());

    await tap(tester, card(find.text(l().realLatency)));
    expect(find.textContaining(l().realLatencyHelp), findsOneWidget);
    expect(find.text('Osaka'), findsOneWidget);
    expect(find.textContaining('Tokyo\n'), findsOneWidget);
    expect(find.text(l().realLatencyTrouble), findsWidgets);

    await tap(tester, find.text(l().realLatencyUnpaired('Elsewhere')));
    expect(find.byType(AddPanelServerForm), findsOneWidget);
  });

  testWidgets('coming back to the page reads the servers again', (
    tester,
  ) async {
    pair();
    await open(tester);
    pair(matchRtt: true, sendRtt: true);

    isActive.value = false;
    await tester.pumpAndSettle();
    expect(card(find.text(l().realLatencyOff)), findsOneWidget);

    isActive.value = true;
    await tester.pumpAndSettle();
    expect(card(find.text(l().realLatencyOn)), findsOneWidget);
  });

  testWidgets('a server that is out of reach is named', (tester) async {
    pair(matchRtt: true, sendRtt: true);
    panels.failures['Osaka status'] = _refused;
    await open(tester);

    expect(card(find.text(l().realLatencyUnread('Osaka'))), findsOneWidget);
    expect(toggled(tester).onChanged, isNull);
  });

  testWidgets('a server that is out of reach keeps no other from being turned '
      'on', (tester) async {
    pair();
    panels
      ..exitLists['Tokyo']!.add(_otherExit())
      ..failures['Kyoto'] = _refused;
    await open(tester, servers: [_tokyo, _osaka, _kyoto]);

    expect(card(find.text(l().realLatencyOff)), findsOneWidget);
    expect(card(find.text(l().realLatencyUnread('Kyoto'))), findsOneWidget);

    await tap(tester, toggle());
    await tap(tester, find.text(l().turnOn));
    expect(changes(), ['Osaka updateLine 7', 'Tokyo updateExit 1']);
    expect(card(find.text(l().realLatencyOn)), findsOneWidget);
    expect(card(find.text(l().realLatencyUnread('Kyoto'))), findsOneWidget);
    expect(toggled(tester).value, isTrue);
    expect(toggled(tester).onChanged, isNotNull);
  });

  testWidgets('with the only next server out of reach, the one that is not '
      'paired is asked for', (tester) async {
    panels
      ..lineLists['Kyoto'] = [_line()]
      ..exitLists['Tokyo'] = [_exit(), _otherExit()]
      ..failures['Kyoto'] = _refused;
    await open(tester, servers: [_tokyo, _kyoto]);

    expect(card(find.text(l().realLatencyUnpaired('Home'))), findsOneWidget);
    expect(card(find.text(l().realLatencyUnread('Kyoto'))), findsOneWidget);
    expect(toggle(), findsNothing);
    await tap(tester, card(find.text(l().add)));
    expect(find.byType(AddPanelServerForm), findsOneWidget);
  });
}

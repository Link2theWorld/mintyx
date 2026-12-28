import 'dart:async';
import 'dart:convert';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/features/form/form.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/panel_admin.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/profiles/panel/exits.dart';
import 'package:fl_clash/views/profiles/panel/exits_form.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/context_menu.dart';
import '../../helpers/fake_panel.dart';
import '../../helpers/preferences.dart';
import '../../helpers/test_app.dart';

const _tokyo = PanelServer(
  id: 'tokyo',
  name: 'Tokyo',
  url: 'https://tokyo.example.com',
  fingerprint: fakePanelCertificate,
);

const _relay = PanelExit(
  id: 1,
  name: 'Osaka relay',
  region: 'jp',
  summary: PanelExitSummary(
    protocol: 'vless',
    host: '198.51.100.8',
    port: 443,
    network: 'raw',
    security: 'reality',
    serverName: 'www.example.com',
  ),
);

const _warp = PanelExit(
  id: 2,
  name: 'WARP',
  summary: PanelExitSummary(
    protocol: 'wireguard',
    host: '162.159.192.1',
    port: 2408,
    udp: true,
    wireguard: PanelExitWireGuard(
      addresses: ['172.16.0.2/32'],
      peerPublicKey: 'peer-key',
      preSharedKey: true,
      reserved: [1, 2, 3],
      mtu: 1420,
    ),
  ),
);

const _local = PanelExit(
  id: 3,
  name: 'Local WARP',
  summary: PanelExitSummary(
    protocol: 'freedom',
    freedom: PanelExitFreedom(interface: 'warp0'),
  ),
);

const _lastHop = PanelExit(
  id: 4,
  name: 'Last hop',
  region: 'jp',
  summary: PanelExitSummary(
    protocol: 'shadowsocks',
    host: '203.0.113.9',
    port: 8388,
    method: '2022-blake3-aes-128-gcm',
  ),
  sockopt: PanelSockopt(keepAliveIdle: 30, congestion: 'bbr', sendRtt: false),
);

const _matching = PanelEngine(
  running: true,
  naive: PanelProcess(binaryFound: true),
  rtt: PanelRtt(xray: true, caddy: true),
);

const _reality = PanelLine(
  id: 10,
  name: 'Reality',
  protocol: PanelProtocols.reality,
  port: 443,
);

const _hysteria = PanelLine(
  id: 11,
  name: 'Hysteria',
  protocol: 'hysteria2',
  port: 8443,
  exitId: 1,
);

Finder _field(String title) => find.descendant(
  of: find.widgetWithText(FormRow, title),
  matching: find.byType(EditableText),
);

bool _invalid(WidgetTester tester, String row) => tester
    .widget<FormRow>(
      find.ancestor(of: _field(row), matching: find.byType(FormRow)),
    )
    .invalid;

Finder _inMenu(String text) =>
    find.descendant(of: find.byType(PopupMenu), matching: find.text(text));

Finder _route(String text) => find.widgetWithText(ListItem<int?>, text);

/// Brings [finder] to the middle of the form, or of the page with no form
/// open, clear of the form's bottom bar.
Future<void> _reveal(
  WidgetTester tester,
  Finder finder, {
  bool up = false,
}) async {
  final form = find.byType(PanelExitForm);
  if (form.evaluate().isNotEmpty) {
    await tester.scrollUntilVisible(
      finder,
      up ? -120 : 120,
      scrollable: find
          .descendant(of: form, matching: find.byType(Scrollable))
          .first,
    );
  }
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String row, String text) async {
  await _reveal(tester, _field(row));
  await tester.enterText(_field(row), text);
  await tester.pump();
}

Future<void> _press(WidgetTester tester, Finder finder) async {
  await _reveal(tester, finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  late FakeSecretStore store;
  late FakePanels panels;

  setUp(() {
    store = FakeSecretStore()..secrets[_tokyo.id] = fakePanelToken;
    panels = FakePanels()
      ..exits = const [_relay, _warp, _local]
      ..lines = const [_reality, _hysteria]
      ..latencies = const PanelExitLatencies(
        exits: [
          PanelExitLatency(id: 1, rttMs: 42.4),
          PanelExitLatency(id: 2, unmeasured: 'udp'),
          PanelExitLatency(id: 3, unmeasured: 'local'),
        ],
      );
  });

  Future<void> pumpExits(WidgetTester tester) async {
    await mockPreferences({
      'panel_servers': json.encode([_tokyo]),
    });
    const size = Size(1000, 2000);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(overrides: panels.overrides(store));
    addTearDown(container.dispose);
    globalState.container = container;
    container.read(viewSizeProvider.notifier).value = size;
    container.read(panelServersProvider);
    await tester.runAsync(pumpEventQueue);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: HostApp(
          navigatorKey: globalState.navigatorKey,
          locale: const Locale('en'),
          builder: (context, child) => wrapAppScopes(context, child!),
          home: PanelExitsView(serverId: _tokyo.id),
        ),
      ),
    );
  }

  Future<void> openEditor(WidgetTester tester, {String? exit}) async {
    final l = currentAppLocalizations;
    await tester.tap(
      exit == null ? find.byTooltip(l.panelExitAdd) : find.text(exit).first,
    );
    await tester.pumpAndSettle();
    expect(find.byType(PanelExitForm), findsOneWidget);
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(
      find.widgetWithText(TextButton, currentAppLocalizations.save),
    );
    await tester.pumpAndSettle();
  }

  Future<void> choose(WidgetTester tester, Finder row, String option) async {
    await _press(tester, row);
    await tester.tap(_inMenu(option));
    await tester.pumpAndSettle();
  }

  testWidgets('lists each exit with its latency and where each line leaves', (
    tester,
  ) async {
    panels.exits = [_relay.copyWith(nextId: 2), _warp, _local];
    await pumpExits(tester);
    expect(find.text('Osaka relay'), findsNothing);

    await tester.pumpAndSettle();
    final l = currentAppLocalizations;

    expect(find.text(l.panelExitsAndRouting), findsOneWidget);
    expect(
      find.text('${l.panelRegionJp} · VLESS · REALITY · 198.51.100.8:443'),
      findsOneWidget,
    );
    expect(find.text('WireGuard · 162.159.192.1:2408'), findsOneWidget);
    expect(find.text('${l.panelExitKindFreedom} · warp0'), findsOneWidget);
    expect(find.text('42 ms'), findsOneWidget);
    expect(find.text(l.panelExitLatencyUdp), findsOneWidget);
    expect(find.text(l.panelExitLatencyLocal), findsOneWidget);
    expect(find.text(l.panelExitRoutingLines), findsOneWidget);
    expect(find.text(l.panelExitRoutingNext), findsOneWidget);
    expect(
      find.textContaining('Osaka relay → WARP → ${l.panelExitRoutingDirect}'),
      findsOneWidget,
    );
    expect(find.textContaining(l.panelExitRoutingPending), findsNothing);
    expect(
      find.descendant(
        of: _route('Reality'),
        matching: find.textContaining('VLESS + REALITY · 443'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: _route('Hysteria'),
        matching: find.textContaining('Hysteria2 · 8443'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a routed line the line list does not have yet shows no '
      'protocol or port', (tester) async {
    await pumpExits(tester);
    await tester.pumpAndSettle();

    panels.lines = [
      ...panels.lines,
      const PanelLine(
        id: 12,
        name: 'Naive',
        protocol: PanelProtocols.naive,
        port: 9443,
      ),
    ];
    ProviderScope.containerOf(
      tester.element(find.byType(PanelExitsView)),
    ).invalidate(panelRoutingProvider(_tokyo.id));
    await tester.pumpAndSettle();

    final placeholder = _route('#12');
    await _reveal(tester, placeholder);
    expect(
      find.descendant(of: placeholder, matching: find.textContaining('·')),
      findsNothing,
    );
  });

  testWidgets('refreshing reloads the page over the connection it has', (
    tester,
  ) async {
    await pumpExits(tester);
    await tester.pumpAndSettle();
    panels.calls.clear();

    await tester.tap(find.byTooltip(currentAppLocalizations.refresh));
    await tester.pumpAndSettle();

    expect(panels.calls, containsAll(['exits', 'routing', 'lines']));
    expect(panels.apis, hasLength(1));
    expect(panels.apis.single.closed, isFalse);
  });

  testWidgets('measuring times every exit now and shows why one failed', (
    tester,
  ) async {
    await pumpExits(tester);
    await tester.pumpAndSettle();
    final l = currentAppLocalizations;
    panels.latencies = const PanelExitLatencies(
      exits: [PanelExitLatency(id: 1, error: 'dial tcp: i/o timeout')],
    );

    await tester.tap(find.byTooltip(l.panelExitMeasure));
    await tester.pumpAndSettle();

    expect(panels.calls, contains('measureExitLatencies'));
    expect(find.text('42 ms'), findsNothing);
    expect(find.text(l.panelExitLatencyFailed), findsOneWidget);
  });

  testWidgets('a panel that cannot be reached says why and retries', (
    tester,
  ) async {
    panels.failures[_tokyo.name] = const PanelException(
      status: 401,
      code: 'unauthorized',
    );
    await pumpExits(tester);
    await tester.pumpAndSettle();
    final l = currentAppLocalizations;

    expect(find.text(l.panelLoadFailed), findsOneWidget);
    expect(find.text(l.panelUnauthorized), findsOneWidget);

    panels.failures.clear();
    await tester.tap(find.text(l.retry));
    await tester.pumpAndSettle();

    expect(find.text('42 ms'), findsOneWidget);
  });

  testWidgets('a share link is previewed before it is added', (tester) async {
    await pumpExits(tester);
    await tester.pumpAndSettle();
    final l = currentAppLocalizations;
    await openEditor(tester);

    await save(tester);
    expect(find.text(l.panelExitLinkRequired), findsOneWidget);
    expect(panels.calls, isNot(contains('createExit')));

    await tester.enterText(
      find
          .descendant(
            of: find.byType(PanelExitForm),
            matching: find.byType(EditableText),
          )
          .first,
      'vless://id@203.0.113.9:443#Seoul',
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(panels.calls, contains('parseExit'));
    expect(find.text(l.panelExitPreview), findsOneWidget);
    await _reveal(tester, find.text('Seoul'));

    await save(tester);

    expect(panels.bodies['createExit'], {
      'name': '',
      'region': '',
      'link': 'vless://id@203.0.113.9:443#Seoul',
    });
    expect(find.byType(PanelExitForm), findsNothing);
    expect(find.text(l.panelExitCreated), findsOneWidget);
  });

  testWidgets('a Shadowsocks 2022 exit is told how far away visitors are, and '
      'a change of its TCP options leaves that alone', (tester) async {
    panels
      ..exits = const [_lastHop]
      ..engine = _matching;
    await pumpExits(tester);
    await tester.pumpAndSettle();
    final l = currentAppLocalizations;
    final tell = find.widgetWithText(FormRow, l.panelExitSendRtt);
    bool on() => tester
        .widget<Switch>(
          find.descendant(of: tell, matching: find.byType(Switch)),
        )
        .value;

    await openEditor(tester, exit: 'Last hop');
    await _reveal(tester, tell);
    expect(on(), isFalse);
    expect(find.text(l.panelExitSendRttHelp), findsOneWidget);
    await _press(tester, tell);
    expect(on(), isTrue);
    expect(find.text(l.panelRttNoXray), findsNothing);
    expect(find.text(l.panelRttNoCaddy), findsNothing);

    panels.nextChangeFailure = const PanelException(
      status: 400,
      code: 'invalid',
      message: 'only a Shadowsocks 2022 exit',
      field: 'sockopt.sendRtt',
    );
    await save(tester);
    await _reveal(tester, tell, up: true);
    expect(tester.widget<FormRow>(tell).invalid, isTrue);

    await save(tester);
    const sockopt = {
      'tcpFastOpen': false,
      'keepAliveIdle': 30,
      'keepAliveInterval': 0,
      'congestion': 'bbr',
    };
    expect(panels.bodies['updateExit 4'], {
      'name': 'Last hop',
      'region': 'jp',
      'sockopt': {...sockopt, 'sendRtt': true},
    });

    await openEditor(tester, exit: 'Last hop');
    await _reveal(tester, tell);
    expect(on(), isTrue);
    await _press(tester, find.text(l.panelExitTcpFastOpen));
    await save(tester);
    expect(panels.bodies['updateExit 4'], {
      'name': 'Last hop',
      'region': 'jp',
      'sockopt': {...sockopt, 'tcpFastOpen': true},
    });
  });

  testWidgets('only a Shadowsocks 2022 exit of a panel that has it can be told '
      'how far away visitors are', (tester) async {
    panels
      ..exits = [
        _lastHop.copyWith(
          id: 5,
          name: 'Older cipher',
          summary: _lastHop.summary.copyWith(method: 'aes-128-gcm'),
        ),
        _relay.copyWith(sockopt: _lastHop.sockopt),
        _lastHop.copyWith(
          id: 6,
          name: 'Older panel',
          sockopt: const PanelSockopt(),
        ),
      ]
      ..engine = _matching;
    await pumpExits(tester);
    await tester.pumpAndSettle();
    final l = currentAppLocalizations;

    for (final name in ['Older cipher', 'Osaka relay', 'Older panel']) {
      await openEditor(tester, exit: name);
      await _reveal(tester, find.text(l.panelExitTcpTitle));
      expect(find.text(l.panelExitShareLink), findsWidgets);
      expect(find.text(l.panelExitSendRtt), findsNothing, reason: name);
      await tester.tap(find.text(l.cancel));
      await tester.pumpAndSettle();
      expect(find.byType(PanelExitForm), findsNothing);
    }
  });

  testWidgets('a link of another kind takes the switch away, and a save says '
      'nothing of it', (tester) async {
    panels
      ..exits = const [_lastHop]
      ..engine = _matching;
    await pumpExits(tester);
    await tester.pumpAndSettle();
    final l = currentAppLocalizations;
    await openEditor(tester, exit: 'Last hop');
    await _press(tester, find.text(l.panelExitSendRtt));

    const link = 'vless://id@203.0.113.9:443#Seoul';
    final box = find
        .descendant(
          of: find.byType(PanelExitForm),
          matching: find.byType(EditableText),
        )
        .first;
    await _reveal(tester, box, up: true);
    await tester.enterText(box, link);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text(l.panelExitPreview), findsOneWidget);
    await _reveal(tester, find.text(l.panelExitTcpTitle));
    expect(find.text(l.panelExitSendRtt), findsNothing);

    await save(tester);
    expect(panels.bodies['updateExit 4'], {
      'name': 'Last hop',
      'region': 'jp',
      'link': link,
      'sockopt': {
        'tcpFastOpen': false,
        'keepAliveIdle': 30,
        'keepAliveInterval': 0,
        'congestion': 'bbr',
      },
    });
  });

  testWidgets('a save that comes before the link was read keeps the switch', (
    tester,
  ) async {
    const link = 'ss://MjAyMg@203.0.113.9:8388#Last';
    const corrected = 'ss://MjAyMg@203.0.113.9:8389#Last';
    panels
      ..linkSummaries[link] = _lastHop.summary
      ..linkSummaries[corrected] = _lastHop.summary
      ..engine = _matching;
    await pumpExits(tester);
    await tester.pumpAndSettle();
    await openEditor(tester);
    final box = find
        .descendant(
          of: find.byType(PanelExitForm),
          matching: find.byType(EditableText),
        )
        .first;
    await tester.enterText(box, link);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await _press(tester, find.text(currentAppLocalizations.panelExitSendRtt));

    await _reveal(tester, box, up: true);
    await tester.enterText(box, corrected);
    await save(tester);

    expect(panels.bodies['createExit'], containsPair('link', corrected));
    expect(
      panels.bodies['createExit'],
      containsPair('sockopt', containsPair('sendRtt', true)),
    );
  });

  testWidgets('a new exit offers the switch once its link reads as a '
      'Shadowsocks 2022 one, and says what this server lacks for it', (
    tester,
  ) async {
    const link = 'ss://MjAyMg@203.0.113.9:8388#Last';
    panels
      ..linkSummaries[link] = _lastHop.summary
      ..engine = _matching.copyWith(rtt: null);
    await pumpExits(tester);
    await tester.pumpAndSettle();
    final l = currentAppLocalizations;
    final tell = find.text(l.panelExitSendRtt);

    Future<void> paste() async {
      await openEditor(tester);
      expect(tell, findsNothing);
      await tester.enterText(
        find
            .descendant(
              of: find.byType(PanelExitForm),
              matching: find.byType(EditableText),
            )
            .first,
        link,
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      await _reveal(tester, find.text(l.panelExitTcpTitle));
    }

    await paste();
    expect(find.text(l.panelExitPreview), findsOneWidget);
    expect(tell, findsNothing);
    await tester.tap(find.text(l.cancel));
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(PanelExitsView)),
    );
    Future<void> answer(PanelRtt rtt) async {
      panels.engine = _matching.copyWith(rtt: rtt);
      container.invalidate(panelOverviewProvider(_tokyo.id));
      await tester.pumpAndSettle();
    }

    await answer(const PanelRtt(xray: true));
    await paste();
    expect(find.text(l.panelRttNoCaddy), findsNothing);
    await _press(tester, tell);
    expect(find.text(l.panelRttNoCaddy), findsOneWidget);
    await answer(const PanelRtt());
    expect(find.text(l.panelRttNoXray), findsOneWidget);
    await answer(const PanelRtt(xray: true, caddy: true));
    expect(find.text(l.panelRttNoXray), findsNothing);

    await save(tester);
    expect(panels.bodies['createExit'], {
      'name': '',
      'region': '',
      'link': link,
      'sockopt': {
        'tcpFastOpen': false,
        'keepAliveIdle': 0,
        'keepAliveInterval': 0,
        'congestion': '',
        'sendRtt': true,
      },
    });
  });

  testWidgets('a freedom exit is added with its TCP options', (tester) async {
    await pumpExits(tester);
    await tester.pumpAndSettle();
    final l = currentAppLocalizations;
    await openEditor(tester);

    await choose(tester, find.text(l.panelExitKind), l.panelExitKindFreedom);
    await _type(tester, l.panelExitFreedomInterface, 'wg1');
    await _press(tester, find.text(l.panelExitTcpFastOpen));
    await _type(tester, l.panelExitTcpKeepAliveIdle, '40000');
    await _reveal(tester, find.textContaining(l.panelExitTcpFastOpenHelp));
    expect(find.textContaining(l.panelExitTcpKeepAliveHelp), findsOneWidget);
    await _type(tester, l.name, 'Out of wg1');
    await save(tester);

    expect(_invalid(tester, l.panelExitTcpKeepAliveIdle), isTrue);
    await _reveal(tester, find.text(l.panelExitTcpKeepAliveRange), up: true);

    await _type(tester, l.panelExitTcpKeepAliveIdle, '30');
    await choose(
      tester,
      find.text(l.panelExitFreedomDomainStrategy),
      'UseIPv4',
    );
    await save(tester);

    expect(panels.bodies['createExit'], {
      'name': 'Out of wg1',
      'region': '',
      'freedom': {
        'sendThrough': '',
        'interface': 'wg1',
        'domainStrategy': 'UseIPv4',
      },
      'sockopt': {
        'tcpFastOpen': true,
        'keepAliveIdle': 30,
        'keepAliveInterval': 0,
        'congestion': '',
      },
    });
    expect(find.byType(PanelExitForm), findsNothing);
  });

  testWidgets('a WireGuard exit keeps its keys unless asked, and the row the '
      'panel refused is marked', (tester) async {
    await pumpExits(tester);
    await tester.pumpAndSettle();
    final l = currentAppLocalizations;
    await openEditor(tester, exit: 'WARP');

    expect(find.text('WireGuard · ${l.panelExitWithPsk}'), findsOneWidget);
    expect(find.textContaining(l.panelExitUdp), findsOneWidget);
    expect(find.text(l.panelExitTcpTitle), findsNothing);

    await _type(tester, 'MTU', '400');
    await save(tester);
    await _reveal(tester, find.text(l.panelExitWgMtuRange), up: true);
    expect(panels.calls, isNot(contains('updateExit 2')));

    await _type(tester, 'MTU', '1280');
    await _press(tester, find.text(l.panelExitWgRemovePsk));
    panels.nextChangeFailure = const PanelException(
      status: 400,
      code: 'invalid',
      message: 'reserved needs three bytes',
      field: 'wireguard.reserved',
    );
    await save(tester);

    await _reveal(
      tester,
      find.text(l.panelInvalid('reserved needs three bytes')),
      up: true,
    );
    await _reveal(tester, _field(l.panelExitWgReserved));
    expect(_invalid(tester, l.panelExitWgReserved), isTrue);

    await save(tester);

    expect(panels.bodies['updateExit 2'], {
      'name': 'WARP',
      'region': '',
      'wireguard': {
        'privateKey': '',
        'preSharedKey': '',
        'addresses': ['172.16.0.2/32'],
        'peerPublicKey': 'peer-key',
        'endpoint': '162.159.192.1:2408',
        'reserved': [1, 2, 3],
        'mtu': 1280,
        'keepAlive': 0,
      },
    });
    expect(find.byType(PanelExitForm), findsNothing);
  });

  testWidgets('an IPv6 exit sets its port apart in the list and its form', (
    tester,
  ) async {
    panels.exits = [
      _relay.copyWith(summary: _relay.summary.copyWith(host: '2001:db8::8')),
    ];
    await pumpExits(tester);
    await tester.pumpAndSettle();
    final l = currentAppLocalizations;

    expect(
      find.text('${l.panelRegionJp} · VLESS · REALITY · [2001:db8::8]:443'),
      findsOneWidget,
    );

    await openEditor(tester, exit: 'Osaka relay');
    final address = find.text('[2001:db8::8]:443');
    await _reveal(tester, address);

    expect(
      find.ancestor(
        of: address,
        matching: find.widgetWithText(FormRow, l.address),
      ),
      findsOneWidget,
    );
  });

  testWidgets('renaming an exit leaves its parameters alone', (tester) async {
    await pumpExits(tester);
    await tester.pumpAndSettle();
    final l = currentAppLocalizations;
    await openEditor(tester, exit: 'Local WARP');

    await _type(tester, l.name, 'Home WARP');
    await choose(tester, find.text(l.panelExitRegion), l.panelRegionHk);
    await save(tester);

    expect(panels.bodies['updateExit 3'], {
      'name': 'Home WARP',
      'region': 'hk',
    });
    expect(find.textContaining('Home WARP'), findsWidgets);
    expect(find.text(l.panelExitSaved), findsOneWidget);
  });

  testWidgets('an edit the panel saved but Xray did not take warns instead '
      'of confirming', (tester) async {
    await pumpExits(tester);
    await tester.pumpAndSettle();
    final l = currentAppLocalizations;
    await openEditor(tester, exit: 'Local WARP');

    await _type(tester, l.name, 'Home WARP');
    panels.nextChangeFailure = const PanelException(
      status: 502,
      code: 'engine',
      message: 'xray exited',
    );
    await save(tester);

    expect(panels.calls, contains('updateExit 3'));
    expect(find.byType(PanelExitForm), findsNothing);
    expect(find.text(l.panelNotApplied('xray exited')), findsOneWidget);
    expect(find.text(l.panelExitSaved), findsNothing);
  });

  testWidgets('an exit is duplicated from its context menu', (tester) async {
    await pumpExits(tester);
    await tester.pumpAndSettle();
    final l = currentAppLocalizations;

    await rightClick(tester, find.text('Osaka relay').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.panelExitDuplicate));
    await tester.pumpAndSettle();

    expect(panels.calls, contains('copyExit 1'));
    expect(find.text('Osaka relay (2)'), findsWidgets);
    expect(find.text(l.panelExitDuplicated('Osaka relay (2)')), findsOneWidget);
  });

  testWidgets('the form duplicates and deletes its exit, then closes', (
    tester,
  ) async {
    await pumpExits(tester);
    await tester.pumpAndSettle();
    final l = currentAppLocalizations;

    await openEditor(tester, exit: 'Local WARP');
    await _press(tester, find.text(l.panelExitDuplicate));

    expect(panels.calls, contains('copyExit 3'));
    expect(find.byType(PanelExitForm), findsNothing);
    expect(find.byType(PanelExitsView), findsOneWidget);
    expect(find.text(l.panelExitDuplicated('Local WARP (2)')), findsOneWidget);

    await openEditor(tester, exit: 'Local WARP (2)');
    await _press(tester, find.text(l.panelExitDelete));
    expect(find.text(l.panelExitDeleteTip('Local WARP (2)')), findsOneWidget);
    await tester.tap(find.text(l.delete).last);
    await tester.pumpAndSettle();

    expect(panels.calls, contains('deleteExit 100'));
    expect(find.byType(PanelExitForm), findsNothing);
    expect(find.byType(PanelExitsView), findsOneWidget);
    expect(find.text('Local WARP (2)'), findsNothing);
    expect(find.text(l.panelExitDeleted), findsOneWidget);
  });

  testWidgets('deleting asks first, and one still in use is deleted only '
      'once the user agrees to unlink it', (tester) async {
    await pumpExits(tester);
    await tester.pumpAndSettle();
    final l = currentAppLocalizations;

    Future<void> askToDelete() async {
      await rightClick(tester, find.text('Osaka relay').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text(l.delete));
      await tester.pumpAndSettle();
      expect(find.text(l.panelExitDeleteTip('Osaka relay')), findsOneWidget);
    }

    await askToDelete();
    await tester.tap(find.text(l.cancel));
    await tester.pumpAndSettle();
    expect(panels.calls, isNot(contains('deleteExit 1')));

    await askToDelete();
    panels.nextChangeFailure = const PanelException(
      status: 409,
      code: 'conflict',
      message: 'used by line Hysteria',
    );
    await tester.tap(find.text(l.delete).last);
    await tester.pumpAndSettle();

    expect(panels.calls, contains('deleteExit 1'));
    expect(find.text(l.panelExitInUse), findsOneWidget);
    expect(find.textContaining('used by line Hysteria'), findsOneWidget);
    expect(find.text('Osaka relay'), findsWidgets);

    await tester.tap(find.text(l.panelExitDeleteAnyway));
    await tester.pumpAndSettle();

    expect(panels.calls, contains('deleteExit 1 unlink'));
    expect(find.text('Osaka relay'), findsNothing);
    expect(find.text(l.panelExitDeleted), findsOneWidget);
  });

  testWidgets('routing changes wait to be applied together and send only '
      'what changed', (tester) async {
    await pumpExits(tester);
    await tester.pumpAndSettle();
    final l = currentAppLocalizations;

    await choose(tester, find.text('Reality'), 'Local WARP');
    await choose(
      tester,
      find.descendant(
        of: _route('Osaka relay').last,
        matching: find.text('Osaka relay'),
      ),
      'WARP',
    );

    expect(find.textContaining(l.panelExitRoutingPending), findsNWidgets(2));
    expect(panels.calls, isNot(contains('updateRouting')));

    await tester.tap(find.byTooltip(l.panelExitRoutingApply(2)));
    await tester.pumpAndSettle();

    expect(panels.bodies['updateRouting'], {
      'lines': [
        {'id': 10, 'exitId': 3},
      ],
      'exits': [
        {'id': 1, 'nextId': 2},
      ],
    });
    expect(find.text(l.panelExitRoutingApplied), findsOneWidget);
    expect(find.textContaining(l.panelExitRoutingPending), findsNothing);
    expect(
      find.textContaining('Osaka relay → WARP → ${l.panelExitRoutingDirect}'),
      findsOneWidget,
    );
  });

  testWidgets('routing on its way out is not offered to be dropped', (
    tester,
  ) async {
    await pumpExits(tester);
    await tester.pumpAndSettle();
    final l = currentAppLocalizations;
    await choose(tester, find.text('Reality'), 'Local WARP');
    final answer = panels.gates['Tokyo updateRouting'] = Completer<void>();
    await tester.tap(find.byTooltip(l.panelExitRoutingApply(1)));
    await tester.pump();

    await globalState.navigatorKey.currentState!.maybePop();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text(l.panelExitRoutingLeaveTip), findsNothing);

    answer.complete();
    await tester.pumpAndSettle();
    expect(find.text(l.panelExitRoutingApplied), findsOneWidget);
  });

  testWidgets('routing marks the exits carrying line traffic and the ones '
      'on the way out that cannot be reached', (tester) async {
    panels
      ..exits = [_relay.copyWith(nextId: 2), _warp, _local]
      ..latencies = const PanelExitLatencies(
        exits: [
          PanelExitLatency(id: 1, error: 'dial tcp: i/o timeout'),
          PanelExitLatency(id: 2, unmeasured: 'inner'),
          PanelExitLatency(id: 3, unmeasured: 'local'),
        ],
      );
    await pumpExits(tester);
    await tester.pumpAndSettle();
    final l = currentAppLocalizations;

    final hysteria = _route('Hysteria');
    await _reveal(tester, hysteria);
    expect(
      find.descendant(
        of: hysteria,
        matching: find.textContaining(l.panelExitRoutingBroken('Osaka relay')),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: _route('Reality'),
        matching: find.textContaining(l.panelExitRoutingBroken('Osaka relay')),
      ),
      findsNothing,
    );

    Finder nextHop(String exit) => _route(exit).last;
    await _reveal(tester, nextHop('Local WARP'));
    for (final exit in ['Osaka relay', 'WARP']) {
      expect(
        find.descendant(
          of: nextHop(exit),
          matching: find.textContaining(l.panelExitRoutingLive),
        ),
        findsOneWidget,
      );
    }
    expect(
      find.descendant(
        of: nextHop('Local WARP'),
        matching: find.textContaining(l.panelExitRoutingIdle),
      ),
      findsOneWidget,
    );

    await choose(tester, find.text('Hysteria'), 'Local WARP');

    expect(
      find.textContaining(l.panelExitRoutingBroken('Osaka relay')),
      findsNothing,
    );
    expect(
      find.descendant(
        of: nextHop('Local WARP'),
        matching: find.textContaining(l.panelExitRoutingLive),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a next hop that would loop back is refused', (tester) async {
    panels.exits = [_relay.copyWith(nextId: 2), _warp, _local];
    await pumpExits(tester);
    await tester.pumpAndSettle();
    final l = currentAppLocalizations;

    await choose(
      tester,
      find.descendant(of: _route('WARP').last, matching: find.text('WARP')),
      'Osaka relay',
    );

    expect(
      find.text(l.panelExitRoutingLoop('WARP → Osaka relay → WARP')),
      findsOneWidget,
    );
    expect(find.textContaining(l.panelExitRoutingPending), findsNothing);
    expect(panels.calls, isNot(contains('updateRouting')));
  });
}

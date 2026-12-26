import 'dart:convert';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/panel.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/add_server.dart';
import 'package:fl_clash/views/profiles/deploy_panel_server.dart';
import 'package:fl_clash/views/profiles/first_server.dart';
import 'package:fl_clash/views/profiles/panel/destinations.dart';
import 'package:fl_clash/views/profiles/panel/visitors_detail.dart';
import 'package:fl_clash/views/profiles/panel_server.dart';
import 'package:fl_clash/views/profiles/profiles.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_panel.dart';
import '../helpers/preferences.dart';
import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';
import 'panel/ops_harness.dart';

const _tokyo = PanelServer(
  id: 'tokyo',
  name: 'Tokyo',
  url: 'https://tokyo.example.com/mintyx',
  fingerprint: fakePanelCertificate,
);
const _osaka = PanelServer(
  id: 'osaka',
  name: 'Osaka',
  url: 'https://osaka.example.com',
  fingerprint: fakePanelCertificate,
);

PanelServer _sshTokyo({Map<int, int> visitorProfiles = const {}}) =>
    PanelServer(
      id: 'ssh-tokyo',
      name: 'Tokyo SSH',
      transport: PanelTransport.ssh,
      sshHost: '203.0.113.7',
      sshPort: 22,
      sshUser: 'mintyx-link',
      sshHostKey: fakeSshHostKey,
      panelAddress: '127.0.0.1:8088',
      visitorProfiles: visitorProfiles,
    );

void main() {
  late FakeSecretStore store;
  late FakePanels panels;

  setUp(() {
    store = FakeSecretStore()
      ..secrets.addAll({
        _tokyo.id: fakePanelToken,
        _osaka.id: fakePanelToken,
        'ssh-tokyo': PanelSecrets(
          token: fakePanelToken,
          privateKey: fakeSshPrivateKey,
        ).encode(),
      });
    panels = FakePanels();
  });

  Future<ProviderContainer> pumpProfiles(
    WidgetTester tester, {
    List<Profile> profiles = const [],
    List<PanelServer> servers = const [_tokyo, _osaka],
  }) async {
    await mockPreferences({'panel_servers': json.encode(servers)});
    tester.view.physicalSize = const Size(900, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(() => TestProfiles(profiles)),
        currentProfileIdProvider.overrideWithBuild(
          (_, _) => profiles.firstOrNull?.id,
        ),
        ...panels.overrides(store),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container.read(viewSizeProvider.notifier).value = const Size(900, 800);
    container.read(panelServersProvider);
    await tester.runAsync(pumpEventQueue);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: HostApp(
          navigatorKey: globalState.navigatorKey,
          locale: const Locale('en'),
          builder: (context, child) => wrapAppScopes(context, child!),
          home: const ProfilesView(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('each panel shows its lines, visitors and traffic, or '
      'why it cannot be reached', (tester) async {
    panels.failures[_osaka.name] = const PanelException(
      status: 500,
      code: 'internal',
    );
    await pumpProfiles(tester, profiles: [Profile.normal(label: 'mine')]);
    final l = currentAppLocalizations;

    expect(find.text(l.serversInUse), findsOneWidget);
    expect(find.text(l.serversManaged), findsOneWidget);
    expect(find.text('mine'), findsOneWidget);
    expect(find.text('Tokyo'), findsOneWidget);
    expect(
      find.textContaining(
        '${l.panelLinesCount(2)} · ${l.panelVisitorsCount(5)} · ',
      ),
      findsOneWidget,
    );
    expect(find.text('Osaka'), findsOneWidget);
    expect(
      find.text('${l.panelUnreachable} · ${l.panelInternalError}'),
      findsOneWidget,
    );
  });

  testWidgets('panels alone keep the page out of its empty state', (
    tester,
  ) async {
    await pumpProfiles(tester, servers: const [_tokyo]);

    expect(find.byType(FirstServer), findsNothing);
    expect(find.text('Tokyo'), findsOneWidget);
    expect(find.text(currentAppLocalizations.serversInUse), findsNothing);
  });

  testWidgets('without panels the section is not shown', (tester) async {
    await pumpProfiles(
      tester,
      profiles: [Profile.normal(label: 'mine')],
      servers: const [],
    );

    final l = currentAppLocalizations;
    expect(find.text(l.serversInUse), findsNothing);
    expect(find.text(l.serversManaged), findsNothing);
  });

  testWidgets('a panel opens its lines and visitors, each with a switch', (
    tester,
  ) async {
    panels
      ..lines = const [
        PanelLine(
          id: 1,
          name: 'Tokyo REALITY',
          protocol: 'vless-reality',
          port: 443,
        ),
      ]
      ..visitors = const [
        PanelVisitor(id: 3, name: 'Alice', usedUp: 512, usedDown: 512),
        PanelVisitor(id: 4, name: 'Bob', disabled: 'quota'),
      ];
    await pumpProfiles(tester, servers: const [_tokyo]);

    await tester.tap(find.text('Tokyo'));
    await tester.pumpAndSettle();
    expect(find.byType(PanelServerView), findsOneWidget);

    Switch switchOf(String name) => tester.widget<Switch>(
      find.descendant(
        of: find.ancestor(
          of: find.text(name),
          matching: find.byType(DecorationListItem),
        ),
        matching: find.byType(Switch),
      ),
    );
    await openPanelTab(tester, PanelDesktopTab.lines);
    expect(find.text('Tokyo REALITY'), findsOneWidget);
    expect(switchOf('Tokyo REALITY').value, isTrue);
    switchOf('Tokyo REALITY').onChanged!(false);
    await tester.pumpAndSettle();

    await openPanelTab(tester, PanelDesktopTab.visitors);
    expect(find.text('Alice'), findsOneWidget);
    expect(find.text('Bob'), findsOneWidget);
    expect(switchOf('Alice').value, isTrue);
    expect(switchOf('Bob').value, isFalse);
    expect(switchOf('Bob').onChanged, isNull);
    switchOf('Alice').onChanged!(false);
    await tester.pumpAndSettle();

    expect(panels.calls, containsAll(['line 1 false', 'visitor 3 false']));
  });

  testWidgets('a panel sums up its lines, names the ports its firewall '
      'blocks, and reloads visitors every 30 seconds', (tester) async {
    panels
      ..lines = const [
        PanelLine(
          id: 1,
          name: 'Tokyo REALITY',
          protocol: 'vless-reality',
          port: 443,
          exitId: 5,
          firewall: 'closed',
        ),
        PanelLine(
          id: 2,
          name: 'Tokyo Hysteria2',
          protocol: 'hysteria2',
          port: 8443,
          firewall: 'closed',
        ),
        PanelLine(
          id: 3,
          name: 'Spare',
          protocol: 'vless-reality',
          port: 2053,
          enabled: false,
          firewall: 'closed',
        ),
      ]
      ..visitors = const [];
    await pumpProfiles(tester, servers: const [_tokyo]);
    tester.view.physicalSize = const Size(900, 1600);

    await tester.tap(find.text('Tokyo'));
    await tester.pumpAndSettle();
    await openPanelTab(tester, PanelDesktopTab.overview);

    expect(find.text('2 / 3', findRichText: true), findsOneWidget);
    expect(find.text('On · 1 via an exit'), findsOneWidget);
    expect(find.text('The firewall blocks 2 lines'), findsOneWidget);

    await openPanelTab(tester, PanelDesktopTab.lines);
    final reminder = find.textContaining(
      'does not let these ports in: 443/tcp, 8443/udp.',
    );
    expect(reminder, findsOneWidget);
    expect(find.textContaining('2053/tcp'), findsNothing);

    await openPanelTab(tester, PanelDesktopTab.visitors);
    expect(
      find.text('No visitors yet. Add one, then send them their subscription.'),
      findsOneWidget,
    );

    int visitorLoads() => panels.calls.where((c) => c == 'visitors').length;
    final loads = visitorLoads();
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();
    expect(visitorLoads(), loads + 1);
  });

  testWidgets('the visitor count and total traffic follow the panel status, '
      'asked for every 30 seconds, and the visitor list reloads from one page '
      'in view at a time', (tester) async {
    panels
      ..status = const PanelStatus(
        lineCount: 0,
        clientCount: 2,
        activeClientCount: 1,
        totalUp: 2048,
        totalDown: 2048,
      )
      ..visitors = const [
        PanelVisitor(id: 3, name: 'Alice', usedUp: 1024, usedDown: 2048),
        PanelVisitor(id: 4, name: 'Bob', disabled: 'manual', usedUp: 1024),
      ];
    await pumpProfiles(tester, servers: const [_tokyo]);
    tester.view.physicalSize = const Size(900, 1600);

    await tester.tap(find.text('Tokyo'));
    await tester.pumpAndSettle();
    await openPanelTab(tester, PanelDesktopTab.overview);

    String traffic(int up, int down) =>
        '↑ ${up.traffic.show} · ↓ ${down.traffic.show}';
    expect(find.text('1 / 2', findRichText: true), findsOneWidget);
    expect(find.text(traffic(2048, 2048)), findsOneWidget);

    panels.status = const PanelStatus(
      lineCount: 0,
      clientCount: 2,
      activeClientCount: 0,
      totalUp: 5120,
      totalDown: 2048,
    );
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();

    expect(find.text('0 / 2', findRichText: true), findsOneWidget);
    expect(find.text(traffic(5120, 2048)), findsOneWidget);

    int visitorLoads() => panels.calls.where((c) => c == 'visitors').length;
    await openPanelTab(tester, PanelDesktopTab.visitors);
    await tester.tap(find.text('Alice'));
    await tester.pumpAndSettle();
    expect(find.byType(PanelVisitorView), findsOneWidget);
    final loads = visitorLoads();
    await tester.pump(const Duration(seconds: 90));
    await tester.pumpAndSettle();

    expect(visitorLoads(), loads + 3);
  });

  testWidgets('with no server, asks for a link or sets one up', (tester) async {
    await pumpProfiles(tester, profiles: const [], servers: const []);
    final l = currentAppLocalizations;

    expect(find.text(l.addServerFirst), findsOneWidget);
    await tester.tap(find.text(l.addServerHaveLink));
    await tester.pumpAndSettle();
    expect(find.byType(AddServerForm), findsOneWidget);
    Navigator.of(tester.element(find.byType(AddServerForm))).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.text(l.addServerMore));
    await tester.pumpAndSettle();
    expect(find.text(l.addServerFile), findsOneWidget);
    expect(find.text(l.addServerPanel), findsOneWidget);
    expect(find.text(l.addServerPaste), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    await tester.tap(find.text(l.addServerOwn));
    await tester.pumpAndSettle();
    expect(find.byType(DeployPanelServerSheet), findsOneWidget);
  });

  testWidgets('an SSH server runs lines and visitors over the tunnel, hides '
      'plain-HTTP warnings, and refreshes imported local visitor profiles', (
    tester,
  ) async {
    final localProfile = Profile.normal(label: 'Tokyo SSH · Myntra');
    final sshServer = _sshTokyo(visitorProfiles: {3: localProfile.id});
    panels
      ..lines = const [
        PanelLine(id: 1, name: 'Tokyo Naive', protocol: 'naive', port: 443),
      ]
      ..visitors = const [PanelVisitor(id: 3, name: 'Myntra')];
    await pumpProfiles(tester, profiles: [localProfile], servers: [sshServer]);

    await tester.tap(find.text('Tokyo SSH'));
    await tester.pumpAndSettle();

    final l = currentAppLocalizations;
    expect(find.byType(PanelServerView), findsOneWidget);
    expect(find.text(l.panelPlainHttpWarning), findsNothing);
    await openPanelTab(tester, PanelDesktopTab.lines);
    expect(find.text('Tokyo Naive'), findsOneWidget);

    await openPanelTab(tester, PanelDesktopTab.visitors);
    await tester.tap(find.text('Myntra'));
    await tester.pumpAndSettle();

    expect(find.byType(PanelVisitorView), findsOneWidget);
    await tester.tap(find.text(l.refreshSubscription));
    await tester.pumpAndSettle();

    expect(find.text(l.refreshVisitorTip('Myntra')), findsOneWidget);
  });
}

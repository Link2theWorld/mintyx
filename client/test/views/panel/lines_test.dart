import 'dart:convert';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/features/form/form.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/panel_admin.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/profiles/panel/destinations.dart';
import 'package:fl_clash/views/profiles/panel/lines.dart';
import 'package:fl_clash/views/profiles/panel_server.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riverpod/misc.dart' show Override;

import '../../helpers/context_menu.dart';
import '../../helpers/fake_panel.dart';
import '../../helpers/preferences.dart';
import '../../helpers/test_app.dart';
import '../../helpers/test_profiles.dart';
import 'ops_harness.dart';

const _tokyo = PanelServer(
  id: 'tokyo',
  name: 'Tokyo',
  url: 'https://tokyo.example.com/mintyx',
  fingerprint: fakePanelCertificate,
);

const _reality = PanelLine(
  id: 1,
  name: 'Tokyo REALITY',
  protocol: PanelProtocols.reality,
  port: 443,
  firewall: 'open',
  reality: PanelReality(
    publicKey: 'public-key',
    shortId: 'ab12',
    serverName: 'www.example.com',
    shortIds: ['ab12'],
    serverNames: ['www.example.com'],
    target: 'www.example.com:443',
  ),
);

const _lastHop = PanelLine(
  id: 5,
  name: 'Last hop',
  protocol: PanelProtocols.shadowsocks,
  port: 8388,
  firewall: 'open',
  shadowsocks: PanelShadowsocks(
    method: '2022-blake3-aes-256-gcm',
    matchRtt: false,
  ),
);

/// Takes each link once, as the real import skips what Home already has.
class _ImportingProfilesAction extends ProfilesAction {
  _ImportingProfilesAction(this.imported);

  final List<String> imported;

  @override
  Future<int> importShareLinks(List<String> links) async {
    final fresh = [
      for (final link in links)
        if (!imported.contains(link)) link,
    ];
    imported.addAll(fresh);
    return fresh.length;
  }
}

class _CdnAdmin extends PanelAdmin {
  @override
  Future<PanelLineSaved> createLine(String id, PanelLineInput line) async =>
      (await super.createLine(id, line)).copyWith(coverCdn: 'Cloudflare');
}

void main() {
  late FakeSecretStore store;
  late FakePanels panels;

  setUp(() {
    store = FakeSecretStore()..secrets[_tokyo.id] = fakePanelToken;
    panels = FakePanels()..lines = const [_reality];
  });

  Future<void> pumpServer(
    WidgetTester tester, {
    List<Override> overrides = const [],
    String? region,
  }) async {
    await mockPreferences({
      'panel_servers': json.encode([_tokyo]),
      'panel_line_region.tokyo': ?region,
    });
    tester.view.physicalSize = const Size(1000, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(TestProfiles.new),
        currentProfileIdProvider.overrideWithBuild((_, _) => null),
        ...panels.overrides(store),
        ...overrides,
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container.read(viewSizeProvider.notifier).value = const Size(1000, 1600);
    container.read(panelServersProvider);
    await tester.runAsync(pumpEventQueue);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: HostApp(
          navigatorKey: globalState.navigatorKey,
          locale: const Locale('en'),
          builder: (context, child) => wrapAppScopes(context, child!),
          home: PanelServerView(serverId: 'tokyo'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await openPanelTab(tester, PanelDesktopTab.lines);
  }

  Finder row(String title) => find.widgetWithText(FormRow, title);

  Finder field(String title) =>
      find.descendant(of: row(title), matching: find.byType(TextFormField));

  String? formError(WidgetTester tester) =>
      tester.widget<FormPage>(find.byType(FormPage)).error;

  bool invalid(WidgetTester tester, String title) =>
      tester.widget<FormRow>(row(title)).invalid;

  String typed(WidgetTester tester, String title) =>
      tester.widget<TextFormField>(field(title)).controller!.text;

  /// The form builds its rows lazily, so a row below the fold needs a scroll.
  Future<void> reveal(WidgetTester tester, Finder finder) async {
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        finder,
        200,
        scrollable: find
            .descendant(
              of: find.byType(FormPage),
              matching: find.byType(Scrollable),
            )
            .first,
      );
    }
    await tester.ensureVisible(finder.first);
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String title, String text) async {
    await reveal(tester, field(title));
    await tester.enterText(field(title), text);
    await tester.pump();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    final finder = find.text(text);
    if (find.byType(FormPage).evaluate().isNotEmpty) {
      await reveal(tester, finder);
    }
    await tester.tap(finder.last);
    await tester.pumpAndSettle();
  }

  /// A form's first page saves from its foot, a page pushed after the type
  /// list from its bar.
  Future<void> save(WidgetTester tester, String label) async {
    final foot = find.widgetWithText(TextButton, label);
    await tester.tap(foot.evaluate().isEmpty ? find.byTooltip(label) : foot);
    await tester.pumpAndSettle();
  }

  /// Taps a form row once it is clear of the bar the form scrolls under.
  Future<void> tapRow(WidgetTester tester, Finder finder) async {
    await reveal(tester, finder);
    await Scrollable.ensureVisible(
      tester.element(finder.first),
      alignment: 0.5,
    );
    await tester.pumpAndSettle();
    await tester.tap(finder.first);
    await tester.pumpAndSettle();
  }

  /// Picks [option] from the pop-up menu of the form row titled [title].
  Future<void> choose(WidgetTester tester, String title, String option) async {
    await tapRow(tester, row(title));
    await tester.tap(find.text(option).last);
    await tester.pumpAndSettle();
  }

  Finder formScrollable() => find
      .descendant(of: find.byType(FormPage), matching: find.byType(Scrollable))
      .first;

  Future<void> scrollToTop(WidgetTester tester) async {
    tester.state<ScrollableState>(formScrollable()).position.jumpTo(0);
    await tester.pumpAndSettle();
  }

  bool onScreen(WidgetTester tester, Finder finder) {
    if (finder.evaluate().isEmpty) {
      return false;
    }
    final viewport = tester.getRect(formScrollable());
    final rect = tester.getRect(finder);
    return rect.top >= viewport.top && rect.bottom <= viewport.bottom;
  }

  Future<void> startLine(WidgetTester tester, String type) async {
    await tester.tap(find.byTooltip(currentAppLocalizations.panelAddLine));
    await tester.pumpAndSettle();
    await tapText(tester, type);
  }

  test('server errors land on the row the web panel puts them on', () {
    const reality = PanelProtocols.reality;
    expect(panelLineFormField('port', PanelProtocols.hysteria2), 'port');
    expect(panelLineFormField('listen', reality), 'listen');
    expect(
      panelLineFormField('reality.serverName', reality),
      'reality.serverNames',
    );
    expect(panelLineFormField('serverName', reality), 'reality.serverNames');
    expect(panelLineFormField('reality.shortIds', reality), 'reality.shortIds');
    expect(
      panelLineFormField('reality.privateKey', reality),
      'reality.privateKey',
    );
    expect(
      panelLineFormField('reality.targetLineId', reality),
      'reality.targetLineId',
    );
    expect(panelLineFormField('obfsPassword', reality), isNull);
    expect(panelLineFormField('xhttp.path', PanelProtocols.hysteria2), isNull);
    expect(
      panelLineFormField('naive.cover', PanelProtocols.naive),
      'naive.cover',
    );
    expect(panelLineFormField('domain', PanelProtocols.naive), 'naive.domain');
    expect(
      panelLineFormField('forward.host', PanelProtocols.forward),
      'forward.host',
    );
    expect(
      panelLineFormField('forward.sources', PanelProtocols.forward),
      'forward.sources',
    );
    expect(panelLineFormField('host', PanelProtocols.forward), 'host');
    expect(panelLineFormField('forward.host', PanelProtocols.naive), isNull);
    const shadowsocks = PanelProtocols.shadowsocks;
    expect(
      panelLineFormField('shadowsocks.matchRtt', shadowsocks),
      'shadowsocks.matchRtt',
    );
    expect(panelLineFormField('shadowsocks.method', shadowsocks), isNull);
    expect(panelLineFormField('protocol', reality), isNull);
    expect(panelLineFormField('', reality), isNull);
  });

  testWidgets('a row shows where its line listens, the exit it leaves through '
      'and the port the firewall still has to open', (tester) async {
    panels
      ..lines = const [
        _reality,
        PanelLine(
          id: 2,
          name: 'Osaka',
          protocol: PanelProtocols.hysteria2,
          port: 8443,
          exitId: 7,
          firewall: 'closed',
        ),
        PanelLine(
          id: 3,
          name: 'Desktop',
          protocol: PanelProtocols.forward,
          port: 3389,
          exitId: 9,
          firewall: 'unknown',
          forward: PanelForward(
            host: '2001:db8::20',
            port: 3389,
            network: 'udp',
            sources: ['203.0.113.0/24'],
          ),
        ),
        PanelLine(
          id: 4,
          name: 'Behind',
          protocol: PanelProtocols.naive,
          port: 9443,
          enabled: false,
          firewall: 'closed',
          naive: PanelNaive(domain: 'naive.example.com', frontLineId: 1),
        ),
      ]
      ..exits = const [PanelExit(id: 7, name: 'Seoul')];
    await pumpServer(tester);
    final l = currentAppLocalizations;

    expect(find.text('VLESS + REALITY · ${l.port} 443'), findsOneWidget);
    expect(find.text('Hysteria2 · ${l.port} 8443'), findsOneWidget);
    expect(find.text(l.panelLineViaExit('Seoul')), findsOneWidget);
    expect(find.text(l.panelLineFirewallClosed('8443/udp')), findsOneWidget);
    expect(
      find.text('→ [2001:db8::20]:3389/udp · ${l.panelLineSources(1)}'),
      findsOneWidget,
    );
    expect(find.text(l.panelLineViaExit('#9')), findsOneWidget);
    expect(find.text(l.panelLineFirewallUnknown('3389/udp')), findsOneWidget);
    expect(find.text('NaiveProxy · ${l.port} 127.0.0.1:9443'), findsOneWidget);
    expect(
      find.text(l.panelLineNaiveFront('Tokyo REALITY', '443')),
      findsOneWidget,
    );
    expect(find.text(l.panelLineFirewallClosed('9443/tcp')), findsNothing);
  });

  testWidgets('a new line starts from its type: Naive waits for Caddy, and a '
      'Hysteria2 draft is checked and then created', (tester) async {
    await pumpServer(tester);
    final l = currentAppLocalizations;

    await tester.tap(find.byTooltip(l.panelAddLine));
    await tester.pumpAndSettle();
    expect(find.text(l.panelLineType), findsOneWidget);
    expect(
      find.text('${l.panelNoCaddy}\n${l.panelLineNaiveRecheck}'),
      findsOneWidget,
    );
    await tester.tap(find.text('NaiveProxy'));
    await tester.pumpAndSettle();
    expect(panels.calls.where((call) => call.startsWith('draftLine')), isEmpty);

    await tapText(tester, 'Hysteria2');
    expect(panels.calls, contains('draftLine hysteria2'));
    expect(find.text(l.panelLineNew), findsWidgets);
    expect(find.textContaining(l.panelLinePortHelp), findsOneWidget);

    await save(tester, l.create);
    expect(formError(tester), l.emptyTip(l.domain));
    expect(invalid(tester, l.domain), isTrue);

    await type(tester, l.domain, ' hy.example.com ');
    await type(tester, l.panelLineCertFile, '/etc/ssl/hy/fullchain.pem');
    expect(formError(tester), l.emptyTip(l.panelLineKeyFile));
    await type(tester, l.panelLineKeyFile, '/etc/ssl/hy/privkey.pem');
    await type(tester, l.panelLineObfsPassword, 'sesame');
    expect(formError(tester), isNull);
    expect(panels.calls, isNot(contains('createLine')));

    await save(tester, l.create);
    expect(panels.bodies['createLine'], {
      'name': 'hysteria2',
      'protocol': PanelProtocols.hysteria2,
      'port': 8443,
      'enabled': true,
      'host': '',
      'listen': '',
      'hysteria2': {
        'domain': 'hy.example.com',
        'certFile': '/etc/ssl/hy/fullchain.pem',
        'keyFile': '/etc/ssl/hy/privkey.pem',
        'obfsPassword': 'sesame',
      },
    });
    expect(find.byType(FormPage), findsNothing);
    expect(find.text('Hysteria2 · ${l.port} 8443'), findsOneWidget);
  });

  testWidgets('a REALITY line asks for the region, then sends the cover sites '
      'and short IDs as the web panel does', (tester) async {
    await pumpServer(tester);
    final l = currentAppLocalizations;

    await startLine(tester, 'VLESS + REALITY');
    expect(find.text(l.panelLineRegionHelp), findsOneWidget);
    await tapText(tester, l.panelRegionJp);
    expect(panels.calls, contains('draftLine vless-reality jp'));
    expect(typed(tester, l.panelLineCoverSite), 'www.example.com');
    expect(typed(tester, l.panelLineTarget), 'www.example.com:443');

    await type(
      tester,
      l.panelLineCoverSite,
      'www.example.com, cdn.example.com,www.example.com',
    );
    await type(tester, l.panelLineShortIds, 'xyz');
    await save(tester, l.create);
    expect(formError(tester), l.panelLineShortIdInvalid);
    expect(invalid(tester, l.panelLineShortIds), isTrue);

    await type(tester, l.panelLineShortIds, '6BA85179E30D4FC2');
    await tapText(tester, l.panelLineAllowNoShortId);
    await type(tester, l.privateKey, ' private-key ');
    await reveal(tester, find.text(l.panelLinePublicKeyPending));
    await reveal(tester, row(l.panelLineAdvanced));
    expect(row(l.panelLineListen), findsNothing);
    await save(tester, l.create);

    final body = panels.bodies['createLine']! as Map<String, Object?>;
    expect(body['port'], 443);
    expect(body['reality'], {
      'publicKey': '',
      'shortId': '',
      'serverName': 'www.example.com',
      'shortIds': ['', '6ba85179e30d4fc2'],
      'serverNames': ['www.example.com', 'cdn.example.com'],
      'target': 'www.example.com:443',
      'privateKey': 'private-key',
    });
    expect(find.byType(FormPage), findsNothing);
  });

  testWidgets('an edit puts a refused field on its row and keeps the form, '
      'and a save Xray did not take still closes it', (tester) async {
    await pumpServer(tester);
    final l = currentAppLocalizations;

    await tester.tap(find.text('Tokyo REALITY'));
    await tester.pumpAndSettle();
    expect(find.text(l.panelLineEdit), findsWidgets);
    expect(
      find.text('${l.panelLineNameHelp}\n${l.panelLineTypeLocked}'),
      findsOneWidget,
    );
    await reveal(tester, row(l.panelLineAdvanced));
    expect(row(l.panelLineListen), findsNothing);

    panels.nextChangeFailure = const PanelException(
      status: 409,
      code: 'conflict',
      field: 'port',
    );
    await save(tester, l.save);
    expect(formError(tester), l.panelPortTaken);
    await reveal(tester, row(l.panelLineListen));
    expect(invalid(tester, l.port), isTrue);

    await type(tester, l.port, '8443');
    expect(formError(tester), isNull);
    expect(invalid(tester, l.port), isFalse);
    expect(find.text(l.panelLineRealityPortRisk), findsOneWidget);

    panels.nextChangeFailure = const PanelException(
      status: 502,
      code: 'engine',
      message: 'xray exited',
    );
    await save(tester, l.save);
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(FormPage), findsNothing);
    expect(find.text(l.panelNotApplied('xray exited')), findsOneWidget);
    expect(panels.bodies['updateLine 1'], {
      'name': 'Tokyo REALITY',
      'protocol': PanelProtocols.reality,
      'port': 8443,
      'enabled': true,
      'host': '',
      'listen': '',
      'reality': {
        'publicKey': 'public-key',
        'shortId': 'ab12',
        'serverName': 'www.example.com',
        'shortIds': ['ab12'],
        'serverNames': ['www.example.com'],
        'target': 'www.example.com:443',
      },
    });
  });

  testWidgets('a Shadowsocks line matches round trips on request, keeps its '
      'method, and says in its form and its row why this server cannot', (
    tester,
  ) async {
    panels
      ..lines = const [_lastHop]
      ..engine = const PanelEngine(running: true, rtt: PanelRtt());
    await pumpServer(tester);
    final l = currentAppLocalizations;
    final rowTrouble = find.text(l.panelLineRttTrouble(l.panelRttNoXray));
    expect(find.text('Shadowsocks · ${l.port} 8388'), findsOneWidget);
    expect(rowTrouble, findsNothing);

    await tester.tap(find.text('Last hop'));
    await tester.pumpAndSettle();
    expect(find.text(l.panelLineMatchRttHelp), findsOneWidget);
    expect(find.text(l.panelRttNoXray), findsNothing);
    await tapRow(tester, row(l.panelLineMatchRtt));
    expect(find.text(l.panelRttNoXray), findsOneWidget);

    await save(tester, l.save);
    expect(panels.bodies['updateLine 5'], {
      'name': 'Last hop',
      'protocol': PanelProtocols.shadowsocks,
      'port': 8388,
      'enabled': true,
      'host': '',
      'listen': '',
      'shadowsocks': {'method': '2022-blake3-aes-256-gcm', 'matchRtt': true},
    });
    expect(find.byType(FormPage), findsNothing);
    expect(rowTrouble, findsOneWidget);
  });

  testWidgets('a panel that cannot match round trips offers no switch, and '
      'its Shadowsocks line still keeps its method', (tester) async {
    panels.lines = [
      _lastHop.copyWith(shadowsocks: const PanelShadowsocks(method: 'aes')),
    ];
    await pumpServer(tester);
    final l = currentAppLocalizations;

    await tester.tap(find.text('Last hop'));
    await tester.pumpAndSettle();
    expect(row(l.panelLineHost), findsOneWidget);
    expect(row(l.panelLineAdvanced), findsOneWidget);
    expect(row(l.panelLineMatchRtt), findsNothing);

    await type(tester, l.name, 'Osaka');
    await save(tester, l.save);
    expect(
      panels.bodies['updateLine 5'],
      containsPair('shadowsocks', {'method': 'aes'}),
    );
  });

  testWidgets('only a line that is on and matches round trips warns, whatever '
      'stops them, and a new line cannot be a Shadowsocks one', (tester) async {
    final matching = _lastHop.copyWith(
      shadowsocks: _lastHop.shadowsocks?.copyWith(matchRtt: true),
    );
    panels
      ..lines = [
        _lastHop,
        matching.copyWith(id: 6, name: 'Off', port: 8389, enabled: false),
        matching.copyWith(id: 7, name: 'On', port: 8390),
      ]
      ..engine = const PanelEngine(running: true);
    await pumpServer(tester);
    final l = currentAppLocalizations;
    final container = ProviderScope.containerOf(
      tester.element(find.byType(PanelServerView)),
    );
    expect(find.textContaining(l.panelLineRttTrouble('')), findsNothing);

    for (final (problem, why) in [
      ('', null),
      ('unsupported', l.panelRttUnsupported),
      ('interface', l.panelRttInterface),
      ('conflict', l.panelRttConflict),
      ('refused', l.panelRttRefused),
      ('newer', l.panelRttRefused),
    ]) {
      panels.engine = PanelEngine(
        running: true,
        rtt: PanelRtt(xray: true, wanted: true, problem: problem),
      );
      container.invalidate(panelOverviewProvider(_tokyo.id));
      await tester.pumpAndSettle();

      expect(
        find.textContaining(l.panelLineRttTrouble('')),
        why == null ? findsNothing : findsOneWidget,
        reason: problem,
      );
      if (why != null) {
        expect(find.text(l.panelLineRttTrouble(why)), findsOneWidget);
      }
    }

    await tester.tap(find.byTooltip(l.panelAddLine));
    await tester.pumpAndSettle();
    expect(find.text('Hysteria2'), findsOneWidget);
    expect(find.text('Shadowsocks'), findsNothing);
  });

  testWidgets('deleting from the row menu says what visitors lose first', (
    tester,
  ) async {
    await pumpServer(tester);
    final l = currentAppLocalizations;

    await rightClick(tester, find.text('Tokyo REALITY'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.delete));
    await tester.pumpAndSettle();
    expect(find.text(l.panelLineDeleteTip('Tokyo REALITY')), findsOneWidget);

    await tester.tap(find.text(l.cancel));
    await tester.pumpAndSettle();
    expect(panels.calls, isNot(contains('deleteLine 1')));

    await rightClick(tester, find.text('Tokyo REALITY'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.delete));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.delete).last);
    await tester.pumpAndSettle();

    expect(panels.calls, contains('deleteLine 1'));
    expect(find.text('Tokyo REALITY'), findsNothing);
  });

  testWidgets('a port forward needs its target and sends each source once', (
    tester,
  ) async {
    await pumpServer(tester);
    final l = currentAppLocalizations;

    await startLine(tester, l.panelLineForward);
    expect(panels.calls, contains('draftLine forward'));
    expect(row(l.panelLineHost), findsNothing);

    await save(tester, l.create);
    expect(formError(tester), l.emptyTip(l.panelLineForwardHost));

    await type(tester, l.panelLineForwardHost, '192.0.2.20');
    expect(formError(tester), l.emptyTip(l.panelLineForwardPort));
    await type(tester, l.panelLineForwardPort, '3389');
    await tapText(tester, 'TCP');
    await tapText(tester, 'UDP');
    final sources = find.descendant(
      of: find.byType(FormPage),
      matching: find.byWidgetPredicate(
        (widget) => widget is TextField && widget.maxLines == null,
      ),
    );
    await reveal(tester, sources);
    await tester.enterText(
      sources,
      '203.0.113.0/24,198.51.100.7\n203.0.113.0/24,',
    );
    await save(tester, l.create);

    expect(
      panels.bodies['createLine'],
      containsPair('forward', {
        'host': '192.0.2.20',
        'port': 3389,
        'network': 'udp',
        'sources': ['203.0.113.0/24', '198.51.100.7'],
      }),
    );
    expect((panels.bodies['createLine']! as Map<String, Object?>)['host'], '');
  });

  testWidgets('a panel that gets certificates itself drafts a Naive line '
      'that needs no files, and a certificate it could not get for where '
      'the domain points marks the domain', (tester) async {
    panels
      ..engine = const PanelEngine(
        running: true,
        naive: PanelProcess(binaryFound: true),
      )
      ..draftLine = (protocol, region) => PanelLineInput(
        name: protocol,
        protocol: protocol,
        port: 8443,
        naive: const PanelNaive(autoCert: true),
      );
    await pumpServer(tester);
    final l = currentAppLocalizations;

    await startLine(tester, 'NaiveProxy');
    await type(tester, l.domain, 'naive.example.com');
    await reveal(tester, row(l.panelLineCertSource));
    expect(
      find.descendant(
        of: row(l.panelLineCertSource),
        matching: find.text(l.panelLineCertAuto),
      ),
      findsOneWidget,
    );
    expect(find.text(l.panelLineCertAutoHelp), findsOneWidget);
    expect(row(l.panelLineCertFile), findsNothing);

    panels.nextChangeFailure = const PanelException(
      status: 409,
      code: 'certificate',
      field: 'elsewhere',
      message: 'naive.example.com points at 192.0.2.9',
    );
    await save(tester, l.create);
    expect(formError(tester), l.panelCertElsewhere);
    expect(invalid(tester, l.domain), isTrue);

    await save(tester, l.create);
    expect(find.byType(FormPage), findsNothing);
    expect((panels.bodies['createLine']! as Map<String, Object?>)['naive'], {
      'domain': 'naive.example.com',
      'certFile': '',
      'keyFile': '',
      'cover': '',
      'autoCert': true,
    });
  });

  testWidgets('a line whose certificate the panel keeps stays that way when '
      'edited, and switching to files asks for them', (tester) async {
    panels.lines = const [
      _reality,
      PanelLine(
        id: 2,
        name: 'Tokyo Hysteria2',
        protocol: PanelProtocols.hysteria2,
        port: 443,
        hysteria2: PanelHysteria2(
          domain: 'hy.example.com',
          certFile: '/var/lib/mintyx/certs/hy.example.com/fullchain.pem',
          keyFile: '/var/lib/mintyx/certs/hy.example.com/privkey.pem',
          autoCert: true,
        ),
      ),
    ];
    await pumpServer(tester);
    final l = currentAppLocalizations;

    await tester.tap(find.text('Tokyo Hysteria2'));
    await tester.pumpAndSettle();
    await type(tester, l.name, 'Tokyo UDP');
    await save(tester, l.save);
    final body = panels.bodies['updateLine 2']! as Map<String, Object?>;
    expect(body['name'], 'Tokyo UDP');
    expect((body['hysteria2']! as Map<String, Object?>)['autoCert'], isTrue);

    await tester.tap(find.text('Tokyo UDP'));
    await tester.pumpAndSettle();
    await choose(tester, l.panelLineCertSource, l.panelLineCertFiles);
    await type(tester, l.panelLineCertFile, '');
    await save(tester, l.save);
    expect(formError(tester), l.emptyTip(l.panelLineCertFile));

    await type(tester, l.panelLineCertFile, '/etc/ssl/hy/fullchain.pem');
    await type(tester, l.panelLineKeyFile, '/etc/ssl/hy/privkey.pem');
    await save(tester, l.save);
    expect(
      (panels.bodies['updateLine 2']! as Map<String, Object?>)['hysteria2'],
      {
        'domain': 'hy.example.com',
        'certFile': '/etc/ssl/hy/fullchain.pem',
        'keyFile': '/etc/ssl/hy/privkey.pem',
        'obfsPassword': '',
        'autoCert': false,
      },
    );
  });

  testWidgets('a Naive cover site behind a CDN is announced once saved', (
    tester,
  ) async {
    panels.engine = const PanelEngine(
      running: true,
      naive: PanelProcess(binaryFound: true),
    );
    await pumpServer(
      tester,
      overrides: [panelAdminProvider.overrideWith(_CdnAdmin.new)],
    );
    final l = currentAppLocalizations;

    await tester.tap(find.byTooltip(l.panelAddLine));
    await tester.pumpAndSettle();
    expect(find.textContaining(l.panelNoCaddy), findsNothing);
    await tapText(tester, 'NaiveProxy');
    await type(tester, l.domain, 'naive.example.com');
    await type(tester, l.panelLineCertFile, '/etc/ssl/n/full.pem');
    await type(tester, l.panelLineKeyFile, '/etc/ssl/n/key.pem');
    await type(tester, l.panelLineCoverSite, 'https://www.example.com');
    await save(tester, l.create);
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(FormPage), findsNothing);
    expect(find.text(l.panelLineCoverCdnNamed('Cloudflare')), findsOneWidget);
    expect((panels.bodies['createLine']! as Map<String, Object?>)['naive'], {
      'domain': 'naive.example.com',
      'certFile': '/etc/ssl/n/full.pem',
      'keyFile': '/etc/ssl/n/key.pem',
      'cover': 'https://www.example.com',
    });
  });

  testWidgets('a draft the panel cannot make says why and stays on the types', (
    tester,
  ) async {
    panels.draftLine = (_, _) =>
        throw const PanelException(status: 500, code: 'internal');
    await pumpServer(tester);
    final l = currentAppLocalizations;

    await startLine(tester, 'Hysteria2');
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text(l.panelInternalError), findsOneWidget);
    expect(find.text(l.panelLineType), findsOneWidget);
    expect(find.byType(FormPage), findsNothing);
  });

  testWidgets('a remembered region skips its page, and another region in the '
      'form replaces only the cover site and target', (tester) async {
    panels.draftLine = (protocol, region) => PanelLineInput(
      name: 'REALITY 443',
      protocol: protocol,
      port: 443,
      reality: PanelReality(
        serverName: 'www.$region.example.com',
        serverNames: ['www.$region.example.com'],
        target: 'www.$region.example.com:443',
      ),
    );
    await pumpServer(tester, region: 'jp');
    final l = currentAppLocalizations;

    await startLine(tester, 'VLESS + REALITY');
    expect(find.text(l.panelLineRegionHelp), findsNothing);
    expect(panels.calls, contains('draftLine vless-reality jp'));
    expect(typed(tester, l.panelLineCoverSite), 'www.jp.example.com');

    await type(tester, l.name, 'Seoul edge');
    await choose(tester, l.panelLineRegion, l.panelRegionKr);
    expect(panels.calls, contains('draftLine vless-reality kr'));
    expect(typed(tester, l.name), 'Seoul edge');
    expect(typed(tester, l.panelLineCoverSite), 'www.kr.example.com');
    expect(typed(tester, l.panelLineTarget), 'www.kr.example.com:443');
    expect(await preferences.getPanelLineRegion('tokyo'), 'kr');

    await save(tester, l.create);
    final body = panels.bodies['createLine']! as Map<String, Object?>;
    expect(body['name'], 'Seoul edge');
    expect((body['reality']! as Map<String, Object?>)['serverNames'], [
      'www.kr.example.com',
    ]);
    expect(find.text(l.panelLineCreatedUseHere), findsOneWidget);
  });

  testWidgets('a new line is offered to this computer, and its row menu '
      "offers it again: each takes the Myntra visitor's link, once", (
    tester,
  ) async {
    const link = 'vless://myntra@tokyo.example.com:443#Seoul-edge';
    final imported = <String>[];
    await pumpServer(
      tester,
      region: 'jp',
      overrides: [
        profilesActionProvider.overrideWith(
          () => _ImportingProfilesAction(imported),
        ),
      ],
    );
    final l = currentAppLocalizations;

    await startLine(tester, 'VLESS + REALITY');
    await type(tester, l.name, 'Seoul edge');
    await save(tester, l.create);
    final created = panels.lines.last;
    expect(created.name, 'Seoul edge');
    panels
      ..visitors = const [
        PanelVisitor(id: 6, name: 'Alice'),
        PanelVisitor(id: 7, name: panelDeployerVisitorName),
      ]
      ..shares = {
        7: PanelShare(
          links: [PanelShareLink(lineId: created.id, uri: link)],
        ),
      };

    await tester.tap(find.text(l.panelLineCreatedUseHere));
    await tester.pumpAndSettle();
    expect(panels.calls.where((call) => call.startsWith('share')), ['share 7']);
    expect(imported, [link]);
    expect(find.text(l.panelLineUsedHere('Seoul edge')), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();

    await rightClick(tester, find.text('Seoul edge'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.panelLineUseHere));
    await tester.pumpAndSettle();
    expect(imported, [link]);
    expect(find.text(l.panelLineAlreadyHere('Seoul edge')), findsOneWidget);
  });

  testWidgets('the row menu says plainly why a line cannot be used here, and '
      'neither a port forward nor a switched-off line offers it', (
    tester,
  ) async {
    panels.lines = const [
      _reality,
      PanelLine(
        id: 2,
        name: 'RDP',
        protocol: PanelProtocols.forward,
        port: 3389,
        forward: PanelForward(host: '192.0.2.20', port: 3389),
      ),
      PanelLine(
        id: 3,
        name: 'Spare',
        protocol: PanelProtocols.hysteria2,
        port: 8443,
        enabled: false,
      ),
    ];
    await pumpServer(tester);
    final l = currentAppLocalizations;

    await rightClick(tester, find.text('Tokyo REALITY'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.panelLineUseHere));
    await tester.pumpAndSettle();
    expect(find.text(l.panelLineHereNoVisitor), findsOneWidget);
    await tester.tap(find.text(l.confirm).last);
    await tester.pumpAndSettle();

    for (final name in ['RDP', 'Spare']) {
      await rightClick(tester, find.text(name));
      await tester.pumpAndSettle();
      expect(find.text(l.edit), findsOneWidget);
      expect(find.text(l.panelLineUseHere), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
    }
  });

  testWidgets('a REALITY line can hand what it does not recognise to a Naive '
      'line, which leads its cover sites', (tester) async {
    panels.lines = const [
      _reality,
      PanelLine(
        id: 4,
        name: 'Naive',
        protocol: PanelProtocols.naive,
        port: 8443,
        naive: PanelNaive(domain: 'naive.example.com'),
      ),
    ];
    await pumpServer(tester, region: '');
    final l = currentAppLocalizations;

    await startLine(tester, 'VLESS + REALITY');
    expect(panels.calls, contains('draftLine vless-reality'));
    expect(row(l.panelLineRegion), findsOneWidget);
    await choose(
      tester,
      l.panelLineTargetKind,
      l.panelLineTargetNaive('Naive', 'naive.example.com'),
    );
    expect(row(l.panelLineRegion), findsNothing);
    expect(row(l.panelLineTarget), findsNothing);
    expect(typed(tester, l.panelLineCoverSite), 'naive.example.com');
    expect(find.textContaining(l.panelLineTargetNaiveHelp), findsOneWidget);

    await save(tester, l.create);
    final reality =
        (panels.bodies['createLine']! as Map<String, Object?>)['reality']!
            as Map<String, Object?>;
    expect(reality['targetLineId'], 4);
    expect(reality['target'], '');
    expect(reality['serverNames'], ['naive.example.com']);
  });

  testWidgets('an XHTTP line behind a CDN needs no certificate', (
    tester,
  ) async {
    await pumpServer(tester);
    final l = currentAppLocalizations;

    await startLine(tester, 'VLESS + XHTTP');
    await type(tester, l.domain, 'cdn.example.com');
    await save(tester, l.create);
    expect(formError(tester), l.emptyTip(l.panelLineCertFile));
    expect(invalid(tester, l.panelLineCertFile), isTrue);

    await choose(tester, l.panelLineSecurity, l.panelLineSecurityNone);
    expect(row(l.panelLineCertFile), findsNothing);
    expect(formError(tester), l.emptyTip(l.panelLinePath));
    await type(tester, l.panelLinePath, '/ray');
    await save(tester, l.create);

    expect((panels.bodies['createLine']! as Map<String, Object?>)['xhttp'], {
      'path': '/ray',
      'domain': 'cdn.example.com',
      'security': 'none',
      'certFile': '',
      'keyFile': '',
    });
    expect(find.byType(FormPage), findsNothing);
  });

  testWidgets('the edit form switches a line off with the rest and deletes '
      'it once confirmed', (tester) async {
    await pumpServer(tester);
    final l = currentAppLocalizations;

    await tester.tap(find.text('Tokyo REALITY'));
    await tester.pumpAndSettle();
    await tapRow(tester, row(l.panelLineEnabled));
    await save(tester, l.save);
    expect(
      (panels.bodies['updateLine 1']! as Map<String, Object?>)['enabled'],
      isFalse,
    );
    expect(find.byType(FormPage), findsNothing);
    expect(find.text(l.panelLineSaved), findsOneWidget);

    await tester.tap(find.text('Tokyo REALITY'));
    await tester.pumpAndSettle();
    await tapRow(tester, row(l.delete));
    expect(find.text(l.panelLineDeleteTip('Tokyo REALITY')), findsOneWidget);
    await tester.tap(find.text(l.cancel).last);
    await tester.pumpAndSettle();
    expect(panels.calls, isNot(contains('deleteLine 1')));
    expect(find.byType(FormPage), findsOneWidget);

    await tapRow(tester, row(l.delete));
    await tester.tap(find.text(l.delete).last);
    await tester.pumpAndSettle();
    expect(panels.calls, contains('deleteLine 1'));
    expect(find.byType(FormPage), findsNothing);
    expect(find.text(l.panelLineDeleted), findsOneWidget);
  });

  testWidgets('a row switch Xray did not take warns as a save does and '
      'reloads the summary', (tester) async {
    await pumpServer(tester);
    final l = currentAppLocalizations;
    int summaries() => panels.calls.where((call) => call == 'status').length;
    final before = summaries();

    panels.nextChangeFailure = const PanelException(
      status: 502,
      code: 'engine',
      message: 'xray exited',
    );
    await tester.tap(
      find.descendant(
        of: find.ancestor(
          of: find.text('Tokyo REALITY'),
          matching: find.byType(DecorationListItem),
        ),
        matching: find.byType(Switch),
      ),
    );
    await tester.pumpAndSettle();

    expect(panels.calls, contains('line 1 false'));
    expect(find.text(l.panelNotApplied('xray exited')), findsOneWidget);
    expect(summaries(), greaterThan(before));
  });

  testWidgets('a Naive line a REALITY line hands connections to is neither '
      'deleted nor switched off under it', (tester) async {
    panels.lines = [
      _reality.copyWith(
        reality: _reality.reality!.copyWith(
          targetLineId: 4,
          serverNames: ['naive.example.com'],
        ),
      ),
      const PanelLine(
        id: 4,
        name: 'Naive',
        protocol: PanelProtocols.naive,
        port: 8443,
        naive: PanelNaive(
          domain: 'naive.example.com',
          certFile: '/etc/ssl/n/full.pem',
          keyFile: '/etc/ssl/n/key.pem',
          frontLineId: 1,
        ),
      ),
    ];
    await pumpServer(tester);
    final l = currentAppLocalizations;

    await rightClick(tester, find.text('Naive'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.delete));
    await tester.pumpAndSettle();
    expect(
      find.text(l.panelLineFrontedDelete('Tokyo REALITY')),
      findsOneWidget,
    );
    expect(find.text(l.panelLineDeleteTip('Naive')), findsNothing);
    await tester.tap(find.text(l.confirm));
    await tester.pumpAndSettle();
    expect(panels.calls, isNot(contains('deleteLine 4')));

    await tester.tap(find.bySemanticsLabel('Naive').last);
    await tester.pumpAndSettle();
    expect(
      find.text(l.panelLineFrontedDisable('Tokyo REALITY')),
      findsOneWidget,
    );
    await tester.tap(find.text(l.confirm));
    await tester.pumpAndSettle();
    expect(panels.calls, isNot(contains('line 4 false')));

    await tester.tap(find.text('Naive'));
    await tester.pumpAndSettle();
    await tapRow(tester, row(l.panelLineEnabled));
    await save(tester, l.save);
    expect(formError(tester), l.panelLineFrontedDisable('Tokyo REALITY'));
    expect(invalid(tester, l.panelLineEnabled), isTrue);
    expect(panels.calls, isNot(contains('updateLine 4')));

    await tapRow(tester, row(l.panelLineEnabled));
    expect(formError(tester), isNull);
    await scrollToTop(tester);
    await type(tester, l.domain, 'other.example.com');
    panels.nextChangeFailure = const PanelException(
      status: 409,
      code: 'conflict',
      field: 'naive.domain',
      message: 'the REALITY line hands connections to this line',
    );
    await save(tester, l.save);
    expect(
      formError(tester),
      l.panelLineFrontedDomain('Tokyo REALITY', 'other.example.com'),
    );
    expect(invalid(tester, l.domain), isTrue);
  });

  testWidgets('a refused save brings the banner and its row back into view', (
    tester,
  ) async {
    await pumpServer(tester);
    final l = currentAppLocalizations;

    await tester.tap(find.text('Tokyo REALITY'));
    await tester.pumpAndSettle();
    await reveal(tester, row(l.delete));
    expect(onScreen(tester, row(l.name)), isFalse);

    panels.nextChangeFailure = const PanelException(
      status: 409,
      code: 'conflict',
      field: 'name',
    );
    await save(tester, l.save);
    expect(formError(tester), l.panelNameTaken);
    expect(onScreen(tester, row(l.name)), isTrue);
    expect(invalid(tester, l.name), isTrue);
  });

  testWidgets('the type list checks for Caddy again when it opens and when '
      'the unavailable Naive row is tapped', (tester) async {
    await pumpServer(tester);
    final l = currentAppLocalizations;
    int engineCalls() => panels.calls.where((call) => call == 'engine').length;
    final loaded = engineCalls();

    await tester.tap(find.byTooltip(l.panelAddLine));
    await tester.pumpAndSettle();
    expect(engineCalls(), loaded + 1);
    expect(find.textContaining(l.panelNoCaddy), findsOneWidget);

    panels.engine = const PanelEngine(
      running: true,
      naive: PanelProcess(binaryFound: true),
    );
    await tester.tap(find.text('NaiveProxy'));
    await tester.pumpAndSettle();
    expect(engineCalls(), loaded + 2);
    expect(find.textContaining(l.panelNoCaddy), findsNothing);
    expect(panels.calls.where((call) => call.startsWith('draftLine')), isEmpty);

    await tapText(tester, 'NaiveProxy');
    expect(panels.calls, contains('draftLine naive'));
  });
}

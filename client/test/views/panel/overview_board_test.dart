import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/panel_admin.dart';
import 'package:fl_clash/providers/panel_overview.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/destinations.dart';
import 'package:fl_clash/views/profiles/panel/overview_board.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_panel.dart';
import '../../helpers/glyph_finders.dart';
import '../../helpers/preferences.dart';
import '../../helpers/test_app.dart';
import '../../helpers/test_profiles.dart';
import 'ops_harness.dart';

const _size = Size(900, 1600);
const _gib = 1024 * 1024 * 1024;
final _timeout = DioException(
  requestOptions: RequestOptions(),
  type: DioExceptionType.connectionTimeout,
);

const _host = PanelHostHealth(
  uptimeSec: 3 * 86400 + 4 * 3600 + 59,
  load: [0.52, 0.4, 0.3],
  cpus: 2,
  memTotal: 2 * _gib,
  memAvailable: _gib,
  disks: [PanelHostDisk(mount: '/', total: 20 * _gib, free: 12 * _gib)],
);

/// A tile's figure for [bytes], with its unit.
String _figure(int bytes) {
  final traffic = bytes.traffic;
  return '${traffic.value} ${traffic.unit}';
}

/// The color of the figure a tile reads [figure] in.
Color? _figureColor(WidgetTester tester, String figure) {
  final text = tester.widget<Text>(find.text(figure));
  Color? color;
  text.textSpan?.visitChildren((span) {
    color ??= span.style?.color;
    return false;
  });
  return color;
}

/// Fails unless [texts] read from top to bottom in this order.
void _expectInOrder(WidgetTester tester, List<String> texts) {
  for (var i = 1; i < texts.length; i++) {
    expect(
      tester.getTopLeft(find.text(texts[i - 1])).dy <
          tester.getTopLeft(find.text(texts[i])).dy,
      isTrue,
      reason: '"${texts[i - 1]}" reads above "${texts[i]}"',
    );
  }
}

void main() {
  late FakePanels panels;
  late List<PanelDesktopTab> opened;
  late List<PanelManagePage> openedPages;
  late ValueNotifier<bool> inView;
  late ValueNotifier<bool> shown;

  setUp(() {
    panels = FakePanels()..hostHealths['Tokyo'] = _host;
    opened = [];
    openedPages = [];
    inView = ValueNotifier(true);
    shown = ValueNotifier(true);
    addTearDown(inView.dispose);
    addTearDown(shown.dispose);
  });

  int asked(String call) =>
      panels.requests.where((request) => request == 'Tokyo $call').length;

  /// Shows the board of [server] as the desktop's overview tab does, in view
  /// while [inView] holds and built while [shown] does.
  Future<ProviderContainer> pumpBoard(
    WidgetTester tester, {
    PanelServer server = opsServer,
  }) async {
    final store = FakeSecretStore()..secrets[server.id] = fakePanelToken;
    await mockPreferences({
      'panel_servers': json.encode([server]),
    });
    tester.view.physicalSize = _size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(() => TestProfiles(const [])),
        currentProfileIdProvider.overrideWithBuild((_, _) => null),
        ...panels.overrides(store),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container.read(viewSizeProvider.notifier).value = _size;
    container.read(panelServersProvider);
    await tester.runAsync(pumpEventQueue);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: HostApp(
          navigatorKey: globalState.navigatorKey,
          locale: const Locale('en'),
          builder: (context, child) => wrapAppScopes(context, child!),
          home: Scaffold(
            title: server.name,
            body: ListenableBuilder(
              listenable: Listenable.merge([inView, shown]),
              builder: (_, child) => TickerMode(
                enabled: inView.value,
                child: shown.value ? child! : const SizedBox.shrink(),
              ),
              child: PanelOverviewBoard(
                serverId: server.id,
                onOpenTab: opened.add,
                onOpenPage: openedPages.add,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('a healthy server reads all good with its readings, nothing to '
      'fix, and a disabled line left out', (tester) async {
    panels.lines = const [
      PanelLine(
        id: 1,
        name: 'Reality',
        protocol: PanelProtocols.reality,
        port: 443,
        exitId: 7,
        firewall: 'open',
      ),
      PanelLine(
        id: 2,
        name: 'Hy2',
        protocol: PanelProtocols.hysteria2,
        port: 8443,
        firewall: 'open',
      ),
      PanelLine(
        id: 3,
        name: 'Spare',
        protocol: PanelProtocols.reality,
        port: 9443,
        enabled: false,
        firewall: 'closed',
      ),
    ];
    await pumpBoard(tester);
    final l = currentAppLocalizations;
    final colorScheme = tester
        .element(find.byType(PanelOverviewBoard))
        .colorScheme;

    expect(find.text(l.panelOverviewAllGood), findsOneWidget);
    expect(
      tester.widget<Text>(find.text(l.panelOverviewAllGood)).style?.color,
      colorScheme.onSurface,
    );
    expect(find.byGlyph(AppGlyphs.checkCircle), findsOneWidget);
    expect(find.byType(DecorationListItem), findsNothing);
    expect(find.text('${l.running} · 25.10.15'), findsOneWidget);
    expect(find.text('Caddy'), findsNothing);
    expect(find.text(l.panelHostUptimeDays(3, 4)), findsOneWidget);

    expect(find.text('4 / 5'), findsOneWidget);
    expect(find.text('2 / 3'), findsOneWidget);
    expect(find.text(l.panelOverviewLinesOn(1)), findsOneWidget);
    expect(
      find.text('↑ ${1024.traffic.show} · ↓ ${0.traffic.show}'),
      findsOneWidget,
    );
    expect(
      find.text('0.52 / 0.40 / 0.30 · ${l.panelHostCpus(2)}'),
      findsOneWidget,
    );
    expect(
      find.text(
        l.panelHostMemoryValue(_gib.traffic.show, (2 * _gib).traffic.show),
      ),
      findsOneWidget,
    );
    expect(find.text(l.panelHostDisk('/')), findsOneWidget);
    expect(find.byType(ProportionBar), findsNWidgets(2));
    expect(_figureColor(tester, '0.52'), colorScheme.onSurface);

    for (final action in [
      l.panelAddLine,
      l.panelAddVisitor,
      l.openInBrowser,
      l.restartXray,
    ]) {
      expect(find.widgetWithText(TonalButton, action), findsOneWidget);
    }
  });

  testWidgets('several issues list the worst first, each in its color with '
      'its fix, and the hero counts them', (tester) async {
    const plain = PanelServer(
      id: 'tokyo',
      name: 'Tokyo',
      url: 'http://203.0.113.7:8088',
      fingerprint: fakePanelCertificate,
    );
    panels
      ..engines['Tokyo'] = const PanelEngine(
        running: true,
        binaryFound: true,
        version: '25.10.15',
        recentRestarts: 3,
        naive: PanelProcess(),
      )
      ..lines = const [
        PanelLine(
          id: 1,
          name: 'Reality',
          protocol: PanelProtocols.reality,
          port: 443,
          firewall: 'closed',
        ),
        PanelLine(
          id: 2,
          name: 'Hy2',
          protocol: PanelProtocols.hysteria2,
          port: 8443,
          firewall: 'closed',
        ),
        PanelLine(
          id: 3,
          name: 'Naive',
          protocol: PanelProtocols.naive,
          port: 9443,
          firewall: 'open',
        ),
      ]
      ..sshPasswordLogin = 'on'
      ..hostHealths['Tokyo'] = const PanelHostHealth(
        uptimeSec: 600,
        load: [4.1, 3.2, 2],
        cpus: 2,
        memTotal: 2 * _gib,
        memAvailable: _gib ~/ 20,
        disks: [
          PanelHostDisk(mount: '/', total: 20 * _gib, free: 12 * _gib),
          PanelHostDisk(mount: '/data', total: 100 * _gib, free: 10 * _gib),
        ],
        level: 'danger',
        issues: [
          PanelHostIssue(kind: 'load', level: 'warn'),
          PanelHostIssue(kind: 'memory', level: 'danger'),
          PanelHostIssue(kind: 'disk', level: 'warn', target: '/data'),
        ],
      );
    final container = await pumpBoard(tester, server: plain);
    final l = currentAppLocalizations;
    final colorScheme = tester
        .element(find.byType(PanelOverviewBoard))
        .colorScheme;
    Finder rowGlyph(Glyph glyph) => find.descendant(
      of: find.byType(DecorationListItem),
      matching: find.byGlyph(glyph),
    );

    expect(find.text(l.panelOverviewNeedsAttention(8)), findsOneWidget);
    expect(
      tester
          .widget<Text>(find.text(l.panelOverviewNeedsAttention(8)))
          .style
          ?.color,
      colorScheme.error,
    );
    _expectInOrder(tester, [
      l.panelXrayRestartingOften,
      l.panelHostMemoryOut,
      l.panelOverviewFirewallClosed(2),
      l.panelOverviewCaddyMissing,
      l.panelHostLoadHigh,
      l.panelHostDiskLow('/data'),
      l.panelOverviewSshPassword,
      l.panelPlainHttpWarning,
    ]);
    expect(rowGlyph(AppGlyphs.error), findsNWidgets(4));
    expect(rowGlyph(AppGlyphs.warning), findsNWidgets(4));
    expect(find.text(l.panelOverviewXrayRestarts(3)), findsOneWidget);
    expect(find.text(l.panelHostMemoryOutHint), findsOneWidget);
    expect(
      find.text(['443/tcp', '8443/udp'].join(l.panelRuleListSeparator)),
      findsOneWidget,
    );
    expect(find.text(l.panelNoCaddy), findsOneWidget);
    expect(find.text(l.panelOverviewSshPasswordDetail), findsOneWidget);
    expect(
      tester.widget<Text>(find.text(l.panelCaddyMissing)).style?.color,
      colorScheme.error,
    );
    expect(_figureColor(tester, '4.10'), colorScheme.warning);
    expect(_figureColor(tester, _figure(10 * _gib)), colorScheme.warning);
    expect(_figureColor(tester, _figure(12 * _gib)), colorScheme.onSurface);
    expect(_figureColor(tester, _figure(_gib ~/ 20)), colorScheme.error);
    for (final fix in [l.panelEngineLogs, l.panelSshKeyGuide]) {
      expect(find.widgetWithText(TonalButton, fix), findsOneWidget);
    }

    await tester.tap(find.widgetWithText(TonalButton, l.panelLines));
    await tester.pumpAndSettle();

    expect(opened, [PanelDesktopTab.lines]);

    panels.reachStatus = const PanelReachStatus(
      enabled: true,
      configured: true,
      targets: [
        PanelReachTarget(lineId: 1, lineName: 'Reality', verdict: 'ip_blocked'),
      ],
    );
    container.listen(panelReachStatusProvider(plain.id), (_, _) {});
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();

    expect(find.text(l.panelOverviewNeedsAttention(9)), findsOneWidget);
    expect(
      find.text(
        l.panelServerLinesIssue(l.panelReachVerdictIpBlocked, 'Reality'),
      ),
      findsOneWidget,
    );
    expect(find.widgetWithText(TonalButton, l.view), findsOneWidget);

    await tester.tap(find.widgetWithText(TonalButton, l.panelAppCenter));
    await tester.pumpAndSettle();

    expect(openedPages, [PanelManagePage.apps]);
  });

  testWidgets('lines the firewall blocks are a danger of their own, apart '
      'from a warning for lines it could not check', (tester) async {
    panels.lines = const [
      PanelLine(
        id: 1,
        name: 'Reality',
        protocol: PanelProtocols.reality,
        port: 443,
        firewall: 'closed',
      ),
      PanelLine(
        id: 2,
        name: 'Hy2',
        protocol: PanelProtocols.hysteria2,
        port: 8443,
        firewall: 'unknown',
      ),
    ];
    await pumpBoard(tester);
    final l = currentAppLocalizations;
    Finder rowOf(String title) => find.ancestor(
      of: find.text(title),
      matching: find.byType(DecorationListItem),
    );

    expect(find.text(l.panelOverviewNeedsAttention(2)), findsOneWidget);
    _expectInOrder(tester, [
      l.panelOverviewFirewallClosed(1),
      l.panelOverviewFirewallUnknown(1),
    ]);
    expect(
      find.descendant(
        of: rowOf(l.panelOverviewFirewallClosed(1)),
        matching: find.text('443/tcp'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: rowOf(l.panelOverviewFirewallClosed(1)),
        matching: find.byGlyph(AppGlyphs.error),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: rowOf(l.panelOverviewFirewallUnknown(1)),
        matching: find.text('8443/udp'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: rowOf(l.panelOverviewFirewallUnknown(1)),
        matching: find.byGlyph(AppGlyphs.warning),
      ),
      findsOneWidget,
    );
  });

  testWidgets('matched round trips read beside the kernels only while a line '
      'asks for them, and warn when this server cannot', (tester) async {
    Future<void> answer(PanelRtt rtt) async {
      panels.engines['Tokyo'] = PanelEngine(running: true, rtt: rtt);
      await tester.pump(const Duration(seconds: 30));
      await tester.pumpAndSettle();
    }

    await pumpBoard(tester);
    final l = currentAppLocalizations;
    final warning = find.descendant(
      of: find.widgetWithText(DecorationListItem, l.panelLineMatchRtt),
      matching: find.byGlyph(AppGlyphs.warning),
    );
    final matched = 'eth0 · ${l.panelOverviewRttConnections(12)}';
    for (final problem in ['', 'refused']) {
      await answer(PanelRtt(xray: true, problem: problem));
      expect(find.text(l.panelLineMatchRtt), findsNothing);
      expect(find.text(l.panelOverviewAllGood), findsOneWidget);
    }

    const working = PanelRtt(
      xray: true,
      wanted: true,
      interfaces: ['eth0'],
      connections: 12,
    );
    await answer(working);
    expect(find.text(l.panelLineMatchRtt), findsOneWidget);
    expect(find.text('${l.panelOverviewRttOn} · $matched'), findsOneWidget);
    expect(find.text(l.panelOverviewAllGood), findsOneWidget);

    await answer(working.copyWith(problem: 'interface'));
    expect(find.text(matched), findsOneWidget);
    expect(find.text(l.panelRttInterface), findsOneWidget);
    expect(find.text(l.panelOverviewNeedsAttention(1)), findsOneWidget);
    expect(warning, findsOneWidget);

    await answer(
      const PanelRtt(
        xray: true,
        wanted: true,
        problem: 'refused',
        detail: 'tc: operation not permitted',
      ),
    );
    expect(find.text(l.panelLineMatchRtt), findsOneWidget);
    expect(
      find.text('${l.panelRttRefused}\ntc: operation not permitted'),
      findsOneWidget,
    );
    expect(warning, findsOneWidget);
  });

  testWidgets('a stopped engine leads the board and is restarted only once '
      'confirmed; a missing one offers no restart', (tester) async {
    panels.engines['Tokyo'] = const PanelEngine(
      binaryFound: true,
      version: '25.10.15',
    );
    await pumpBoard(tester);
    final l = currentAppLocalizations;
    final colorScheme = tester
        .element(find.byType(PanelOverviewBoard))
        .colorScheme;
    final stopped = '${l.panelOverviewStopped} · 25.10.15';

    expect(find.text(l.panelOverviewXrayDown), findsOneWidget);
    expect(find.text(l.xrayStopped), findsOneWidget);
    expect(find.text(l.panelOverviewXrayStoppedDetail), findsOneWidget);
    expect(
      tester.widget<Text>(find.text(stopped)).style?.color,
      colorScheme.error,
    );

    await tester.tap(find.widgetWithText(TonalButton, l.restart));
    await tester.pumpAndSettle();

    expect(find.text(l.restartXrayTip), findsOneWidget);
    expect(asked('restart'), 0);

    await tapDialogButton(tester, l.cancel);

    expect(asked('restart'), 0);

    await tester.tap(find.widgetWithText(TonalButton, l.restartXray));
    await tester.pumpAndSettle();
    await tapDialogButton(tester, l.restart);

    expect(asked('restart'), 1);

    panels.engines['Tokyo'] = const PanelEngine();
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();

    expect(find.text(l.panelOverviewXrayDown), findsOneWidget);
    expect(find.text(l.xrayNotFound), findsOneWidget);
    expect(find.text(l.panelOverviewXrayMissingDetail), findsOneWidget);
    expect(find.text(l.panelOverviewNotFound), findsOneWidget);
    expect(find.widgetWithText(TonalButton, l.restart), findsNothing);
  });

  testWidgets('a host that cannot answer marks its readings unavailable and '
      'leaves the rest standing', (tester) async {
    panels.failures['Tokyo hostHealth'] = _timeout;
    await pumpBoard(tester);
    final l = currentAppLocalizations;

    expect(find.text(l.panelOverviewAllGood), findsOneWidget);
    expect(find.text(l.panelHostUnavailable), findsNWidgets(4));
    expect(find.text(l.panelHostDisks), findsOneWidget);
    expect(find.text('—'), findsNWidgets(3));
    expect(find.text('4 / 5'), findsOneWidget);
  });

  testWidgets('a panel too old to report on its host shows no host readings', (
    tester,
  ) async {
    panels.hostHealths.clear();
    await pumpBoard(tester);
    final l = currentAppLocalizations;

    expect(find.text(l.panelOverviewAllGood), findsOneWidget);
    for (final reading in [
      l.panelHostUptime,
      l.panelHostLoad,
      l.panelHostMemory,
      l.panelHostDisks,
      l.panelHostUnavailable,
    ]) {
      expect(find.text(reading), findsNothing);
    }
    expect(find.text('4 / 5'), findsOneWidget);
  });

  testWidgets('a panel that stops answering says why over the readings it '
      'gave last', (tester) async {
    await pumpBoard(tester);
    final l = currentAppLocalizations;
    final unanswered = userFacingErrorMessage(_timeout, l);

    panels.failures['Tokyo'] = _timeout;
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();

    expect(find.text(l.panelUnreachable), findsOneWidget);
    expect(find.text(unanswered), findsOneWidget);
    expect(find.text(l.panelOverviewAllGood), findsNothing);
    expect(find.text('4 / 5'), findsOneWidget);
    expect(find.text(l.panelHostUptimeDays(3, 4)), findsOneWidget);
    expect(find.text(l.retry), findsNothing);
  });

  testWidgets('a panel that never answered offers to try again', (
    tester,
  ) async {
    panels.failures['Tokyo'] = _timeout;
    await pumpBoard(tester);
    final l = currentAppLocalizations;

    expect(find.text(l.panelUnreachable), findsOneWidget);
    expect(find.text(l.panelOverviewAllGood), findsNothing);

    panels.failures.remove('Tokyo');
    await tester.tap(find.text(l.retry));
    await tester.pumpAndSettle();

    expect(find.text(l.panelOverviewAllGood), findsOneWidget);
  });

  testWidgets('the visitors and lines tiles open their tabs; the others are '
      'readings only', (tester) async {
    await pumpBoard(tester);
    final l = currentAppLocalizations;

    await tester.tap(find.text(l.panelVisitors));
    await tester.tap(find.text(l.panelLines));
    await tester.tap(find.text(l.totalTraffic));
    await tester.tap(find.text(l.panelHostMemory));
    await tester.pumpAndSettle();

    expect(opened, [PanelDesktopTab.visitors, PanelDesktopTab.lines]);
  });

  testWidgets('the board says when the panel gave the answer it shows, also '
      'one given before the board was built', (tester) async {
    final container = await pumpBoard(tester);
    final overview = panelOverviewProvider(opsServer.id);
    DateTime answeredAt() => container.read(overview).requireValue.answeredAt;
    DateTime? shownTime() => tester
        .widget<LastUpdateTimeText>(find.byType(LastUpdateTimeText))
        .lastUpdateDate;
    final first = answeredAt();
    final asks = asked('status');
    expect(shownTime(), first);

    // Everything the board shows stays answered while it is gone.
    for (final provider in <ProviderListenable<Object?>>[
      overview,
      panelHostHealthProvider(opsServer.id),
      panelLinesProvider(opsServer.id),
      panelSshPasswordLoginProvider(opsServer.id),
    ]) {
      addTearDown(container.listen(provider, (_, _) {}).close);
    }
    inView.value = false;
    shown.value = false;
    await tester.pump();
    shown.value = true;
    await tester.pump();

    expect(asked('status'), asks);
    expect(shownTime(), first);

    inView.value = true;
    await tester.pumpAndSettle();

    expect(asked('status'), asks + 1);
    expect(answeredAt(), isNot(first));
    expect(shownTime(), answeredAt());
  });

  testWidgets('the board asks again for the overview and host every 30 '
      'seconds only while in view, and for nothing else', (tester) async {
    await pumpBoard(tester);
    final status = asked('status');
    final host = asked('hostHealth');
    final kinds = {
      for (final request in panels.requests) request.split(' ').last,
    };

    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();

    expect(asked('status'), status + 1);
    expect(asked('hostHealth'), host + 1);

    inView.value = false;
    await tester.pump();
    await tester.pump(const Duration(seconds: 90));
    await tester.pumpAndSettle();

    expect(asked('status'), status + 1);
    expect(asked('hostHealth'), host + 1);

    inView.value = true;
    await tester.pumpAndSettle();

    expect(asked('status'), status + 2);
    expect(asked('hostHealth'), host + 2);

    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();

    expect(asked('status'), status + 3);
    expect(asked('hostHealth'), host + 3);
    expect(asked('lines'), 1);
    expect(asked('sshPasswordLogin'), 1);
    expect({
      for (final request in panels.requests) request.split(' ').last,
    }, kinds);
  });
}

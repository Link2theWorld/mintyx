import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/mintyx.dart';
import 'package:fl_clash/common/panel.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/common/panel_pairing_issue.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/all_visitors.dart';
import 'package:fl_clash/views/profiles/panel/destinations.dart';
import 'package:fl_clash/views/profiles/panel/visitors_detail.dart';
import 'package:fl_clash/views/profiles/panel_server.dart';
import 'package:fl_clash/views/profiles/profiles.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/context_menu.dart';
import '../helpers/fake_panel.dart';
import '../helpers/glyph_finders.dart';
import '../helpers/preferences.dart';
import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';
import 'panel/ops_harness.dart' show openPanelTab;

const _tokyo = PanelServer(
  id: 'tokyo',
  name: 'Tokyo',
  url: 'https://tokyo.example.com',
  fingerprint: fakePanelCertificate,
);
const _osaka = PanelServer(
  id: 'osaka',
  name: 'Osaka',
  url: 'https://osaka.example.com',
  fingerprint: fakePanelCertificate,
);
const _frankfurt = PanelServer(
  id: 'frankfurt',
  name: 'Frankfurt',
  url: 'https://frankfurt.example.com',
  fingerprint: fakePanelCertificate,
);
const _servers = [_tokyo, _osaka, _frankfurt];
final _nagoya = PanelServer(
  id: 'nagoya',
  name: 'Nagoya',
  transport: PanelTransport.ssh,
  sshHost: '203.0.113.9',
  sshUser: 'mintyx-link',
  sshHostKey: fakeSshHostKey,
  panelAddress: '127.0.0.1:8088',
);
final _nagoyaSecret = PanelSecrets(
  token: fakePanelToken,
  privateKey: fakeSshPrivateKey,
).encode();
const _size = Size(900, 1400);
const _gib = 1024 * 1024 * 1024;
final _timeout = DioException(
  requestOptions: RequestOptions(),
  type: DioExceptionType.connectionTimeout,
);

bool _isRed(WidgetTester tester, String name) => tester
    .widget<Card>(
      find.ancestor(of: find.text(name), matching: find.byType(Card)).first,
    )
    .isError;

/// Fails unless [texts] read in this order, row by row.
void _expectInOrder(WidgetTester tester, List<String> texts) {
  for (var i = 1; i < texts.length; i++) {
    final before = tester.getTopLeft(find.text(texts[i - 1]));
    final after = tester.getTopLeft(find.text(texts[i]));
    expect(
      before.dy < after.dy || (before.dy == after.dy && before.dx < after.dx),
      isTrue,
      reason: '"${texts[i - 1]}" reads before "${texts[i]}"',
    );
  }
}

/// What the app last put on the clipboard.
ValueGetter<String?> _watchClipboard(WidgetTester tester) {
  String? copied;
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'Clipboard.setData') {
      copied = (call.arguments as Map)['text'] as String?;
    }
    return null;
  });
  addTearDown(
    () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
  );
  return () => copied;
}

/// The color of the part of a text that reads [part].
Color? _colorOf(WidgetTester tester, String part) {
  final text = tester.widget<Text>(find.textContaining(part));
  Color? color;
  text.textSpan?.visitChildren((span) {
    if (span is TextSpan && (span.text?.contains(part) ?? false)) {
      color = span.style?.color;
      return false;
    }
    return true;
  });
  return color ?? text.style?.color;
}

void main() {
  late FakeSecretStore store;
  late FakePanels panels;

  setUp(() {
    store = FakeSecretStore()
      ..secrets.addAll({
        for (final server in _servers) server.id: fakePanelToken,
      });
    panels = FakePanels();
  });

  /// Opens the profiles page on [servers], or with null on the list saved
  /// last, as a restart would.
  Future<ProviderContainer> pumpProfiles(
    WidgetTester tester, {
    List<PanelServer>? servers = _servers,
    bool settle = true,
  }) async {
    if (servers != null) {
      await mockPreferences({'panel_servers': json.encode(servers)});
    }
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
          home: const ProfilesView(),
        ),
      ),
    );
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump();
    }
    return container;
  }

  String summary({int ok = 0, int attention = 0}) {
    final l = currentAppLocalizations;
    return [
      if (ok > 0) l.panelServersOk(ok),
      if (attention > 0) l.panelServersNeedAttention(attention),
    ].join(' · ');
  }

  int asked(String server, String call) =>
      panels.requests.where((request) => request == '$server $call').length;

  group('groups', () {
    Future<void> openGroups(WidgetTester tester, String server) async {
      await rightClick(tester, find.text(server));
      await tester.pumpAndSettle();
      await tester.tap(find.text(currentAppLocalizations.panelMoveToGroup));
      await tester.pumpAndSettle();
    }

    Future<void> moveToNewGroup(
      WidgetTester tester,
      String server,
      String name,
    ) async {
      final l = currentAppLocalizations;
      await openGroups(tester, server);
      await tester.tap(find.text(l.panelNewGroup));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(InputDialog),
          matching: find.byType(EditableText),
        ),
        name,
      );
      await tester.tap(find.text(l.submit));
      await tester.pumpAndSettle();
    }

    testWidgets('servers move into groups from their menu and list by group, '
        'stay so after a restart, and an emptied group goes away', (
      tester,
    ) async {
      await pumpProfiles(tester);
      final l = currentAppLocalizations;

      expect(find.text(l.panelUngrouped), findsNothing);
      _expectInOrder(tester, ['Tokyo', 'Osaka', 'Frankfurt']);

      await moveToNewGroup(tester, 'Tokyo', '  Asia ');
      _expectInOrder(tester, [
        'Asia',
        'Tokyo',
        l.panelUngrouped,
        'Osaka',
        'Frankfurt',
      ]);

      await moveToNewGroup(tester, 'Frankfurt', 'Europe');
      await openGroups(tester, 'Osaka');
      expect(find.byGlyph(AppGlyphs.check), findsNothing);
      await tester.tap(find.text('Asia').last);
      await tester.pumpAndSettle();

      _expectInOrder(tester, ['Asia', 'Tokyo', 'Osaka', 'Europe', 'Frankfurt']);
      expect(find.text(l.panelUngrouped), findsNothing);

      await tester.pumpWidget(const SizedBox());
      final restarted = await pumpProfiles(tester, servers: null);

      expect(
        {
          for (final server in restarted.read(panelServersProvider))
            server.name: server.group,
        },
        {'Tokyo': 'Asia', 'Osaka': 'Asia', 'Frankfurt': 'Europe'},
      );
      _expectInOrder(tester, ['Asia', 'Tokyo', 'Osaka', 'Europe', 'Frankfurt']);

      await openGroups(tester, 'Frankfurt');
      expect(find.byGlyph(AppGlyphs.check), findsOneWidget);
      await tester.tap(find.text(l.panelRemoveFromGroup));
      await tester.pumpAndSettle();

      expect(find.text('Europe'), findsNothing);
      _expectInOrder(tester, [
        'Asia',
        'Tokyo',
        'Osaka',
        l.panelUngrouped,
        'Frankfurt',
      ]);
    });

    testWidgets('a group needs a name', (tester) async {
      await pumpProfiles(tester);
      final l = currentAppLocalizations;

      await moveToNewGroup(tester, 'Tokyo', '   ');

      expect(find.byType(InputDialog), findsOneWidget);
      expect(find.text(l.emptyTip(l.panelGroupName)), findsOneWidget);
    });
  });

  testWidgets('a server whose Xray stopped or whose line is blocked turns red '
      'with the reason and counts as needing attention until it recovers', (
    tester,
  ) async {
    panels
      ..engines['Osaka'] = const PanelEngine(binaryFound: true)
      ..reachStatuses['Frankfurt'] = const PanelReachStatus(
        enabled: true,
        configured: true,
        targets: [
          PanelReachTarget(
            lineId: 1,
            lineName: 'Frankfurt REALITY',
            verdict: 'port_blocked',
          ),
          PanelReachTarget(lineId: 2, lineName: 'Frankfurt XHTTP'),
        ],
      );
    await pumpProfiles(tester);
    final l = currentAppLocalizations;

    expect(_isRed(tester, 'Tokyo'), isFalse);
    expect(_isRed(tester, 'Osaka'), isTrue);
    expect(find.text(l.xrayStopped), findsOneWidget);
    expect(_isRed(tester, 'Frankfurt'), isTrue);
    expect(
      find.text(
        l.panelServerLinesIssue(
          l.panelReachVerdictPortBlocked,
          'Frankfurt REALITY',
        ),
      ),
      findsOneWidget,
    );
    expect(find.text(summary(ok: 1, attention: 2)), findsOneWidget);

    panels
      ..engines.remove('Osaka')
      ..reachStatuses.remove('Frankfurt');
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();

    expect(_isRed(tester, 'Osaka'), isFalse);
    expect(_isRed(tester, 'Frankfurt'), isFalse);
    expect(find.text(l.xrayStopped), findsNothing);
    expect(find.text(summary(ok: 3)), findsOneWidget);
  });

  testWidgets('a server that stops answering holds up no other row, which '
      'are asked again every 30 seconds; it turns red as unreachable once it '
      'times out, and back once it answers', (tester) async {
    await pumpProfiles(tester);
    final l = currentAppLocalizations;
    final unreachable =
        '${l.panelUnreachable} · ${userFacingErrorMessage(_timeout, l)}';
    PanelStatus lines(int count) => PanelStatus(
      lineCount: count,
      clientCount: 1,
      activeClientCount: 1,
      totalUp: 0,
      totalDown: 0,
    );
    expect(find.text(summary(ok: 3)), findsOneWidget);

    final hang = panels.gates['Osaka'] = Completer<void>();
    panels
      ..failures['Osaka'] = _timeout
      ..statuses['Tokyo'] = lines(7)
      ..statuses['Frankfurt'] = lines(9);
    final (tokyo, osaka, frankfurt) = (
      asked('Tokyo', 'status'),
      asked('Osaka', 'status'),
      asked('Frankfurt', 'status'),
    );
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();

    expect(asked('Tokyo', 'status'), tokyo + 1);
    expect(asked('Osaka', 'status'), osaka + 1);
    expect(asked('Frankfurt', 'status'), frankfurt + 1);
    expect(find.textContaining(l.panelLinesCount(7)), findsOneWidget);
    expect(find.textContaining(l.panelLinesCount(9)), findsOneWidget);
    expect(_isRed(tester, 'Osaka'), isFalse);
    expect(find.text(summary(ok: 3)), findsOneWidget);

    hang.complete();
    panels.gates.remove('Osaka');
    await tester.pumpAndSettle();

    expect(_isRed(tester, 'Osaka'), isTrue);
    expect(find.text(unreachable), findsOneWidget);
    expect(find.text(summary(ok: 2, attention: 1)), findsOneWidget);

    panels.statuses['Tokyo'] = lines(8);
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();

    expect(asked('Osaka', 'status'), osaka + 2);
    expect(find.textContaining(l.panelLinesCount(8)), findsOneWidget);
    expect(find.text(unreachable), findsOneWidget);

    panels.failures.remove('Osaka');
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();

    expect(_isRed(tester, 'Osaka'), isFalse);
    expect(find.textContaining(l.panelUnreachable), findsNothing);
    expect(find.text(summary(ok: 3)), findsOneWidget);
  });

  testWidgets('a server whose panel could not be opened is opened anew once '
      'it can be', (tester) async {
    store.secrets.remove(_frankfurt.id);
    await pumpProfiles(tester);

    expect(_isRed(tester, 'Frankfurt'), isTrue);
    expect(find.text(summary(ok: 2, attention: 1)), findsOneWidget);

    store.secrets[_frankfurt.id] = fakePanelToken;
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();

    expect(_isRed(tester, 'Frankfurt'), isFalse);
    expect(find.text(summary(ok: 3)), findsOneWidget);
  });

  testWidgets('servers are asked again only while the list is in view, and '
      'once it stands still again after coming back into view', (tester) async {
    await pumpProfiles(tester);

    await tester.tap(find.text('Tokyo'));
    await tester.pumpAndSettle();
    expect(find.byType(PanelServerView), findsOneWidget);
    final osaka = asked('Osaka', 'status');
    await tester.pump(const Duration(seconds: 90));
    await tester.pumpAndSettle();

    expect(asked('Osaka', 'status'), osaka);

    Navigator.of(tester.element(find.byType(PanelServerView))).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(asked('Osaka', 'status'), osaka);

    await tester.pumpAndSettle();

    expect(asked('Osaka', 'status'), osaka + 1);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump(const Duration(seconds: 60));
    await tester.pumpAndSettle();

    expect(asked('Osaka', 'status'), osaka + 1);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(asked('Osaka', 'status'), osaka + 2);

    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();

    expect(asked('Osaka', 'status'), osaka + 3);
  });

  testWidgets('a row spins only until its server first answers, not while '
      'it is asked again', (tester) async {
    final first = panels.gates['Tokyo'] = Completer<void>();
    await pumpProfiles(tester, settle: false);
    Finder spinnerOf(String server) => find.descendant(
      of: find.ancestor(of: find.text(server), matching: find.byType(Card)),
      matching: find.byType(ActivityIndicator),
    );

    expect(spinnerOf('Tokyo'), findsOneWidget);
    expect(find.text(_tokyo.host), findsOneWidget);
    expect(spinnerOf('Osaka'), findsNothing);
    expect(find.text(summary(ok: 2)), findsOneWidget);

    first.complete();
    panels.gates.remove('Tokyo');
    await tester.pumpAndSettle();
    expect(spinnerOf('Tokyo'), findsNothing);

    final again = panels.gates['Tokyo'] = Completer<void>();
    await tester.pump(const Duration(seconds: 30));
    await tester.pump();

    expect(asked('Tokyo', 'status'), 2);
    expect(spinnerOf('Tokyo'), findsNothing);
    expect(find.text(_tokyo.host), findsNothing);
    expect(find.text(summary(ok: 3)), findsOneWidget);

    again.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('a host running low adds an amber note to its row without '
      'counting, and one past the danger line turns the row red', (
    tester,
  ) async {
    panels
      ..hostHealths['Tokyo'] = const PanelHostHealth(
        level: 'warn',
        issues: [PanelHostIssue(kind: 'disk', level: 'warn', target: '/')],
      )
      ..hostHealths['Osaka'] = const PanelHostHealth(
        level: 'danger',
        issues: [
          PanelHostIssue(kind: 'memory', level: 'danger'),
          PanelHostIssue(kind: 'load', level: 'warn'),
        ],
      );
    await pumpProfiles(tester);
    final l = currentAppLocalizations;
    final colorScheme = tester.element(find.text('Tokyo')).colorScheme;

    expect(_isRed(tester, 'Tokyo'), isFalse);
    expect(
      find.textContaining(
        '${l.panelHostDiskLow('/')} · ${l.panelLinesCount(2)} · ',
      ),
      findsOneWidget,
    );
    expect(_colorOf(tester, l.panelHostDiskLow('/')), colorScheme.warning);
    expect(_isRed(tester, 'Osaka'), isTrue);
    expect(
      find.text('${l.panelHostMemoryOut} · ${l.panelHostLoadHigh}'),
      findsOneWidget,
    );
    expect(_colorOf(tester, l.panelHostLoadHigh), colorScheme.warning);
    expect(find.text(summary(ok: 2, attention: 1)), findsOneWidget);
  });

  testWidgets('a server page sums up its host, readings past a line in their '
      'color with what to do about the worst; an older panel has none', (
    tester,
  ) async {
    panels.hostHealths['Tokyo'] = const PanelHostHealth(
      uptimeSec: 3 * 86400 + 4 * 3600 + 59,
      load: [0.52, 0.4, 4.1],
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
    await pumpProfiles(tester, servers: const [_tokyo, _osaka]);
    final l = currentAppLocalizations;

    await tester.tap(find.text('Tokyo'));
    await tester.pumpAndSettle();
    await openPanelTab(tester, PanelDesktopTab.overview);
    final colorScheme = tester
        .element(find.byType(PanelServerView))
        .colorScheme;
    Color? levelOf(String issue) => tester
        .widget<GlyphIcon>(
          find
              .descendant(
                of: find.ancestor(
                  of: find.text(issue),
                  matching: find.byType(DecorationListItem),
                ),
                matching: find.byType(GlyphIcon),
              )
              .first,
        )
        .color;

    expect(find.text(l.panelHostUptimeDays(3, 4)), findsOneWidget);
    expect(levelOf(l.panelHostMemoryOut), colorScheme.error);
    expect(find.text(l.panelHostMemoryOutHint), findsOneWidget);
    expect(levelOf(l.panelHostLoadHigh), colorScheme.warning);
    expect(
      find.text('0.52 / 0.40 / 4.10 · ${l.panelHostCpus(2)}'),
      findsNWidgets(2),
    );
    expect(levelOf(l.panelHostDiskLow('/data')), colorScheme.warning);
    expect(find.text(l.panelHostDiskLow('/')), findsNothing);
    expect(find.text(l.panelHostDiskFullHint), findsNothing);
    expect(find.text(l.panelHostDisk('/')), findsOneWidget);
    expect(find.text(l.panelHostDisk('/data')), findsOneWidget);
    expect(
      find.text(
        l.panelHostDiskValue(
          (12 * _gib).traffic.show,
          (20 * _gib).traffic.show,
        ),
      ),
      findsOneWidget,
    );

    Navigator.of(tester.element(find.byType(PanelServerView))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Osaka'));
    await tester.pumpAndSettle();
    await openPanelTab(tester, PanelDesktopTab.overview);

    expect(find.byType(PanelServerView), findsOneWidget);
    expect(find.text(l.panelHostLoad), findsNothing);
    expect(find.text(l.panelHostMemory), findsNothing);
  });

  testWidgets('a server page asks again for its overview and host once it '
      'stands still and every 30 seconds, marking readings the host gave none '
      'of, and spins its refresh button only for a refresh asked for', (
    tester,
  ) async {
    panels.hostHealths['Tokyo'] = const PanelHostHealth(
      level: 'danger',
      issues: [PanelHostIssue(kind: 'disk', level: 'danger', target: '/')],
    );
    await pumpProfiles(tester);
    final l = currentAppLocalizations;
    final status = asked('Tokyo', 'status');
    Finder refreshSpinner() => find.descendant(
      of: find.byTooltip(l.refresh),
      matching: find.byType(ActivityIndicator),
    );

    await tester.tap(find.text('Tokyo'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(asked('Tokyo', 'status'), status);
    expect(refreshSpinner(), findsNothing);

    await tester.pumpAndSettle();

    expect(asked('Tokyo', 'status'), status + 1);

    await openPanelTab(tester, PanelDesktopTab.overview);

    expect(asked('Tokyo', 'status'), status + 2);
    expect(find.text(l.panelHostDiskFullHint), findsOneWidget);

    panels
      ..hostHealths['Tokyo'] = const PanelHostHealth(cpus: 2)
      ..engines['Tokyo'] = const PanelEngine(
        binaryFound: true,
        version: '25.10.15',
      );
    final polled = panels.gates['Tokyo status'] = Completer<void>();
    await tester.pump(const Duration(seconds: 30));
    await tester.pump();

    expect(asked('Tokyo', 'status'), status + 3);
    expect(refreshSpinner(), findsNothing);

    polled.complete();
    panels.gates.remove('Tokyo status');
    await tester.pumpAndSettle();

    expect(find.text(l.panelHostDiskFullHint), findsNothing);
    expect(find.text(l.panelHostUnavailable), findsNWidgets(4));
    expect(find.text('${l.panelOverviewStopped} · 25.10.15'), findsOneWidget);

    final tapped = panels.gates['Tokyo status'] = Completer<void>();
    await tester.tap(find.byTooltip(l.refresh));
    await tester.pump();

    expect(refreshSpinner(), findsOneWidget);

    tapped.complete();
    panels.gates.remove('Tokyo status');
    await tester.pumpAndSettle();

    expect(refreshSpinner(), findsNothing);
  });

  testWidgets('a server page that stops answering keeps what it showed with '
      'a note saying so, and comes back once the panel answers again', (
    tester,
  ) async {
    await pumpProfiles(tester);
    final l = currentAppLocalizations;
    final unanswered = userFacingErrorMessage(_timeout, l);

    await tester.tap(find.text('Tokyo'));
    await tester.pumpAndSettle();
    await openPanelTab(tester, PanelDesktopTab.overview);
    expect(find.text('${l.running} · 25.10.15'), findsOneWidget);

    panels.failures['Tokyo'] = _timeout;
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();

    expect(find.text(l.panelUnreachable), findsOneWidget);
    expect(find.text(unanswered), findsOneWidget);
    expect(find.text(l.retry), findsNothing);
    expect(find.text('${l.running} · 25.10.15'), findsOneWidget);
    expect(find.text(l.panelLines), findsWidgets);

    final status = asked('Tokyo', 'status');
    final retried = panels.gates['Tokyo status'] = Completer<void>();
    panels
      ..failures.remove('Tokyo')
      ..engines['Tokyo'] = const PanelEngine(running: true, version: '26.1.0');
    await tester.pump(const Duration(seconds: 30));
    await tester.pump();

    expect(asked('Tokyo', 'status'), status + 1);
    expect(find.text(l.panelUnreachable), findsOneWidget);
    expect(find.text('${l.running} · 25.10.15'), findsOneWidget);

    retried.complete();
    panels.gates.remove('Tokyo status');
    await tester.pumpAndSettle();

    expect(find.text(l.panelUnreachable), findsNothing);
    expect(find.text('${l.running} · 26.1.0'), findsOneWidget);
  });

  testWidgets('a server page whose panel never answered keeps its error page '
      'while asked again every 30 seconds, and fills in once it answers', (
    tester,
  ) async {
    panels.failures['Osaka'] = _timeout;
    await pumpProfiles(tester);
    final l = currentAppLocalizations;

    await tester.tap(find.text('Osaka'));
    await tester.pumpAndSettle();
    expect(find.text(l.panelUnreachable), findsOneWidget);
    expect(find.text(l.retry), findsOneWidget);

    final status = asked('Osaka', 'status');
    final retried = panels.gates['Osaka status'] = Completer<void>();
    await tester.pump(const Duration(seconds: 30));
    await tester.pump();

    expect(asked('Osaka', 'status'), status + 1);
    expect(find.text(l.retry), findsOneWidget);
    expect(find.text(l.panelLines), findsNothing);

    retried.complete();
    panels.gates.remove('Osaka status');
    await tester.pumpAndSettle();
    expect(find.text(l.retry), findsOneWidget);

    panels.failures.remove('Osaka');
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();

    expect(asked('Osaka', 'status'), status + 2);
    expect(find.text(l.panelUnreachable), findsNothing);

    await openPanelTab(tester, PanelDesktopTab.overview);
    expect(find.text('${l.running} · 25.10.15'), findsOneWidget);
  });

  testWidgets('a host that alone fails to answer leaves its row and the rest '
      'of the server page as they are, saying so in its own section', (
    tester,
  ) async {
    const failure = PanelException(status: 500, code: 'internal');
    panels
      ..hostHealths['Tokyo'] = const PanelHostHealth(
        level: 'danger',
        issues: [PanelHostIssue(kind: 'memory', level: 'danger')],
      )
      ..failures['Tokyo hostHealth'] = failure;
    await pumpProfiles(tester);
    final l = currentAppLocalizations;

    expect(_isRed(tester, 'Tokyo'), isFalse);
    expect(find.text(summary(ok: 3)), findsOneWidget);

    await tester.tap(find.text('Tokyo'));
    await tester.pumpAndSettle();
    await openPanelTab(tester, PanelDesktopTab.overview);

    expect(find.text(l.panelHostUnavailable), findsWidgets);
    expect(find.text(l.panelHostMemoryOut), findsNothing);
    expect(find.text(l.panelUnreachable), findsNothing);
    expect(find.text('${l.running} · 25.10.15'), findsOneWidget);
  });

  group('needs pairing again', () {
    testWidgets('a server whose pairing is gone, turned away or no longer '
        'matches turns red as needing pairing again in place of unreachable '
        'and counts as needing attention until it is paired again', (
      tester,
    ) async {
      store.secrets
        ..remove(_tokyo.id)
        ..[_nagoya.id] = _nagoyaSecret;
      panels.failures
        ..['Osaka'] = const PanelException(status: 401, code: 'unauthorized')
        ..['Frankfurt'] = _timeout;
      await pumpProfiles(
        tester,
        servers: [
          ..._servers,
          _nagoya.copyWith(sshHostKey: fakeEd25519Key().publicKeyAuthorized),
        ],
      );
      final l = currentAppLocalizations;

      for (final server in ['Tokyo', 'Osaka', 'Nagoya']) {
        expect(_isRed(tester, server), isTrue, reason: server);
      }
      expect(find.text(l.panelNeedsPairing), findsNWidgets(3));
      expect(
        find.text(
          '${l.panelUnreachable} · ${userFacingErrorMessage(_timeout, l)}',
        ),
        findsOneWidget,
      );
      expect(find.text(summary(attention: 4)), findsOneWidget);

      store.secrets[_tokyo.id] = fakePanelToken;
      panels.failures.remove('Osaka');
      await tester.pump(const Duration(seconds: 30));
      await tester.pumpAndSettle();

      expect(_isRed(tester, 'Tokyo'), isFalse);
      expect(_isRed(tester, 'Osaka'), isFalse);
      expect(find.text(l.panelNeedsPairing), findsOneWidget);
      expect(find.text(summary(ok: 2, attention: 2)), findsOneWidget);
    });

    testWidgets('an SSH server page that never answered for want of its '
        'pairing walks through the deployer, then gives the command for a '
        'terminal, which copies, and fills in once the server is paired '
        'again', (tester) async {
      final copied = _watchClipboard(tester);
      final opened = <Uri>[];
      final launch = launchMintyxGuide;
      launchMintyxGuide = (uri) async {
        opened.add(uri);
        return true;
      };
      addTearDown(() => launchMintyxGuide = launch);
      await pumpProfiles(tester, servers: [_nagoya]);
      final l = currentAppLocalizations;
      final command = panelRepairCommand(_nagoya)!;

      await tester.tap(find.text('Nagoya'));
      await tester.pumpAndSettle();

      expect(
        command,
        'mintyx-deploy myntra -host 203.0.113.9 -name Nagoya -no-client',
      );
      expect(find.text(l.panelNeedsPairing), findsOneWidget);
      expect(
        find.text(l.panelNeedsPairingSsh('203.0.113.9', '22')),
        findsOneWidget,
      );
      expect(find.textContaining(l.panelTokenMissing), findsNothing);
      expect(find.text(l.panelRepairTerminal), findsOneWidget);
      expect(find.text(command), findsOneWidget);
      expect(find.text(l.panelUnreachable), findsNothing);

      await tester.ensureVisible(find.text(l.mintyxGetDeployer));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l.mintyxGetDeployer));
      expect(opened, [mintyxQuickStart('en')]);

      await tester.ensureVisible(find.text(l.copy));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l.copy));
      await tester.pumpAndSettle();

      expect(copied(), command);

      store.secrets[_nagoya.id] = _nagoyaSecret;
      await tester.pump(const Duration(seconds: 30));
      await tester.pumpAndSettle();

      expect(find.text(l.panelNeedsPairing), findsNothing);
      await openPanelTab(tester, PanelDesktopTab.overview);
      expect(find.text('${l.running} · 25.10.15'), findsOneWidget);
    });

    testWidgets('a direct server page turned away asks for a new connection '
        'code and has no command to copy', (tester) async {
      panels.failures['Osaka'] = const PanelException(
        status: 401,
        code: 'unauthorized',
      );
      await pumpProfiles(tester);
      final l = currentAppLocalizations;

      await tester.tap(find.text('Osaka'));
      await tester.pumpAndSettle();

      expect(find.text(l.panelNeedsPairing), findsOneWidget);
      expect(
        find.text('${l.panelUnauthorized}\n${l.panelNeedsPairingDirect}'),
        findsOneWidget,
      );
      expect(find.textContaining('mintyx-deploy'), findsNothing);
      expect(find.text(l.copy), findsNothing);
      expect(find.text(l.retry), findsOneWidget);
    });

    testWidgets('a server page turned away after it answered keeps what it '
        'showed and says it needs pairing again, with the deployer and the '
        'command to copy', (tester) async {
      final copied = _watchClipboard(tester);
      final opened = <Uri>[];
      final launch = launchMintyxGuide;
      launchMintyxGuide = (uri) async {
        opened.add(uri);
        return true;
      };
      addTearDown(() => launchMintyxGuide = launch);
      store.secrets[_nagoya.id] = _nagoyaSecret;
      await pumpProfiles(tester, servers: [_nagoya]);
      final l = currentAppLocalizations;
      final command = panelRepairCommand(_nagoya)!;

      await tester.tap(find.text('Nagoya'));
      await tester.pumpAndSettle();
      await openPanelTab(tester, PanelDesktopTab.overview);
      expect(find.text('${l.running} · 25.10.15'), findsOneWidget);

      panels.failures['Nagoya'] = const PanelSshException(
        PanelSshIssue.authFailed,
      );
      await tester.pump(const Duration(seconds: 30));
      await tester.pumpAndSettle();

      expect(find.text(l.panelNeedsPairing), findsOneWidget);
      expect(find.text(l.panelSshAuthFailed), findsOneWidget);
      expect(
        find.text(l.panelNeedsPairingSsh('203.0.113.9', '22')),
        findsOneWidget,
      );
      expect(find.text(l.panelRepairTerminal), findsOneWidget);
      expect(find.text(command), findsOneWidget);
      expect(find.text(l.panelUnreachable), findsNothing);
      expect(find.text('${l.running} · 25.10.15'), findsOneWidget);

      await tester.tap(find.text(l.mintyxGetDeployer));
      expect(opened, [mintyxQuickStart('en')]);

      await tester.tap(find.text(l.copy));
      await tester.pumpAndSettle();

      expect(copied(), command);
    });

    testWidgets('a direct server page turned away after it answered keeps '
        'what it showed and asks for a new connection code, with nothing to '
        'copy', (tester) async {
      await pumpProfiles(tester);
      final l = currentAppLocalizations;

      await tester.tap(find.text('Osaka'));
      await tester.pumpAndSettle();
      await openPanelTab(tester, PanelDesktopTab.overview);
      expect(find.text('${l.running} · 25.10.15'), findsOneWidget);

      panels.failures['Osaka'] = const PanelException(
        status: 401,
        code: 'unauthorized',
      );
      await tester.pump(const Duration(seconds: 30));
      await tester.pumpAndSettle();

      expect(find.text(l.panelNeedsPairing), findsOneWidget);
      expect(find.text(l.panelUnauthorized), findsOneWidget);
      expect(find.text(l.panelNeedsPairingDirect), findsOneWidget);
      expect(find.textContaining('mintyx-deploy'), findsNothing);
      expect(find.text(l.copy), findsNothing);
      expect(find.text(l.panelUnreachable), findsNothing);
      expect(find.text('${l.running} · 25.10.15'), findsOneWidget);
    });
  });

  group('all visitors', () {
    Finder onPage(Finder finder) => find.descendant(
      of: find.byType(PanelAllVisitorsView),
      matching: finder,
    );

    Future<void> openAllVisitors(WidgetTester tester) async {
      await tester.tap(
        find.byTooltip(currentAppLocalizations.panelAllVisitors),
      );
    }

    Future<void> choose(WidgetTester tester, String menu, String item) async {
      await tester.tap(find.byTooltip(menu));
      await tester.pumpAndSettle();
      await tester.tap(find.text(item).last);
      await tester.pumpAndSettle();
    }

    testWidgets('lists the visitors of every server, the most recently active '
        'first and the idle last, sorts by usage, filters by group or server, '
        'opens one, and asks every server again once back and still', (
      tester,
    ) async {
      final now = DateTime.now();
      panels
        ..visitorLists['Tokyo'] = [
          PanelVisitor(
            id: 1,
            name: 'Alice',
            lastActiveAt: now.subtract(const Duration(hours: 3)),
            reportsLastActive: true,
            usedDown: 300,
          ),
          const PanelVisitor(
            id: 2,
            name: 'Idle',
            reportsLastActive: true,
            usedDown: 9000,
          ),
        ]
        ..visitorLists['Osaka'] = [
          PanelVisitor(
            id: 3,
            name: 'Bob',
            lastActiveAt: now.subtract(const Duration(minutes: 5)),
            reportsLastActive: true,
            usedDown: 100,
          ),
        ]
        ..visitorLists['Frankfurt'] = const [
          PanelVisitor(id: 4, name: 'Carol', usedDown: 5000),
        ];
      await pumpProfiles(
        tester,
        servers: [
          _tokyo.copyWith(group: 'Asia'),
          _osaka.copyWith(group: 'Asia'),
          _frankfurt,
        ],
      );
      final l = currentAppLocalizations;

      await openAllVisitors(tester);
      await tester.pumpAndSettle();

      expect(asked('Tokyo', 'visitors'), 1);
      expect(onPage(find.text(l.panelVisitorsCount(4))), findsOneWidget);
      _expectInOrder(tester, ['Bob', 'Alice', 'Idle', 'Carol']);
      expect(
        find.text(l.panelVisitorLastActive(l.panelLastActiveNever)),
        findsOneWidget,
      );
      expect(find.text(l.panelVisitorLastActive('—')), findsOneWidget);

      await choose(tester, l.sort, l.panelSortUsage);
      _expectInOrder(tester, ['Idle', 'Carol', 'Alice', 'Bob']);

      await choose(tester, l.filter, 'Asia');
      expect(
        onPage(find.text('Asia · ${l.panelVisitorsCount(3)}')),
        findsOneWidget,
      );
      expect(find.text('Carol'), findsNothing);
      _expectInOrder(tester, ['Idle', 'Alice', 'Bob']);

      await choose(tester, l.filter, l.panelUngrouped);
      expect(find.text('Carol'), findsOneWidget);
      expect(find.text('Alice'), findsNothing);

      await choose(tester, l.filter, 'Osaka');
      expect(
        onPage(find.text('Osaka · ${l.panelVisitorsCount(1)}')),
        findsOneWidget,
      );
      expect(find.text('Idle'), findsNothing);

      await tester.tap(find.text('Bob'));
      await tester.pumpAndSettle();

      expect(find.byType(PanelVisitorView), findsOneWidget);
      expect(find.text('Bob'), findsWidgets);

      final visitors = asked('Tokyo', 'visitors');
      Navigator.of(tester.element(find.byType(PanelVisitorView))).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(asked('Tokyo', 'visitors'), visitors);

      await tester.pumpAndSettle();

      expect(asked('Tokyo', 'visitors'), visitors + 1);
    });

    testWidgets('names a server still loading or not answering, and asks '
        'again every 30 seconds while in view', (tester) async {
      panels
        ..visitorLists['Tokyo'] = const [PanelVisitor(id: 1, name: 'Alice')]
        ..visitorLists['Osaka'] = const [PanelVisitor(id: 3, name: 'Bob')]
        ..visitorLists['Frankfurt'] = const [PanelVisitor(id: 4, name: 'Carol')]
        ..failures['Osaka'] = _timeout;
      await pumpProfiles(tester);
      final l = currentAppLocalizations;
      final gate = panels.gates['Tokyo'] = Completer<void>();

      await openAllVisitors(tester);
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }

      expect(
        find.descendant(
          of: find.ancestor(
            of: onPage(find.text('Tokyo')),
            matching: find.byType(DecorationListItem),
          ),
          matching: find.byType(ActivityIndicator),
        ),
        findsOneWidget,
      );
      expect(onPage(find.text('Osaka')), findsOneWidget);
      expect(
        onPage(
          find.text(
            '${l.panelUnreachable} · ${userFacingErrorMessage(_timeout, l)}',
          ),
        ),
        findsOneWidget,
      );
      expect(onPage(find.text('Carol')), findsOneWidget);

      gate.complete();
      panels.gates.remove('Tokyo');
      await tester.pumpAndSettle();

      expect(onPage(find.text('Alice')), findsOneWidget);
      expect(onPage(find.text('Tokyo')), findsNothing);

      panels.failures.remove('Osaka');
      final visitors = asked('Tokyo', 'visitors');
      await tester.pump(const Duration(seconds: 30));
      await tester.pumpAndSettle();

      expect(asked('Tokyo', 'visitors'), visitors + 1);
      expect(onPage(find.text('Bob')), findsOneWidget);
      expect(onPage(find.textContaining(l.panelUnreachable)), findsNothing);
    });

    testWidgets('names a server that needs pairing again as such, apart '
        'from one that cannot be reached', (tester) async {
      const kyoto = PanelServer(
        id: 'kyoto',
        name: 'Kyoto',
        url: 'https://kyoto.example.com',
        fingerprint: fakePanelCertificate,
      );
      store.secrets
        ..remove(_osaka.id)
        ..[kyoto.id] = fakePanelToken;
      panels
        ..visitorLists['Tokyo'] = const [PanelVisitor(id: 1, name: 'Alice')]
        ..failures['Kyoto'] = const PanelException(
          status: 401,
          code: 'unauthorized',
        )
        ..failures['Frankfurt'] = _timeout;
      await pumpProfiles(tester, servers: [..._servers, kyoto]);
      final l = currentAppLocalizations;

      await openAllVisitors(tester);
      await tester.pumpAndSettle();

      for (final server in ['Osaka', 'Kyoto']) {
        expect(
          find.descendant(
            of: find.ancestor(
              of: onPage(find.text(server)),
              matching: find.byType(DecorationListItem),
            ),
            matching: find.text(l.panelNeedsPairing),
          ),
          findsOneWidget,
          reason: server,
        );
      }
      expect(onPage(find.text('Frankfurt')), findsOneWidget);
      expect(
        onPage(
          find.text(
            '${l.panelUnreachable} · ${userFacingErrorMessage(_timeout, l)}',
          ),
        ),
        findsOneWidget,
      );
      expect(onPage(find.text('Alice')), findsOneWidget);
    });

    testWidgets('a server the credential store would not open is not asked '
        'for again until the user refreshes, however often it comes back '
        'into view', (tester) async {
      store.declined.add(_osaka.id);
      await pumpProfiles(tester);
      int reads() => store.reads.where((id) => id == _osaka.id).length;

      expect(_isRed(tester, 'Osaka'), isTrue);
      expect(reads(), 1);

      await tester.pump(const Duration(seconds: 60));
      await tester.pumpAndSettle();
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      await openAllVisitors(tester);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 30));
      await tester.pumpAndSettle();

      expect(reads(), 1);
      expect(asked('Osaka', 'visitors'), 0);

      await tester.tap(onPage(find.byTooltip(currentAppLocalizations.refresh)));
      await tester.pumpAndSettle();

      expect(reads(), 2);
      expect(store.reads.where((id) => id == _tokyo.id), hasLength(1));
    });
  });
}

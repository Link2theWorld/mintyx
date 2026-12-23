import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/manager/hotkey_manager.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/pages/home.dart';
import 'package:fl_clash/providers/action.dart';
import 'package:fl_clash/views/profiles/panel/apps.dart';
import 'package:fl_clash/views/profiles/panel/desktop/desktop_apps.dart';
import 'package:fl_clash/views/profiles/panel/desktop/desktop_icons.dart';
import 'package:fl_clash/views/profiles/panel/desktop/dock.dart';
import 'package:fl_clash/views/profiles/panel/desktop/window_frame.dart';
import 'package:fl_clash/views/profiles/panel/desktop_tabs.dart';
import 'package:fl_clash/views/profiles/panel/route_graph.dart';
import 'package:fl_clash/views/profiles/panel/route_graph/nodes.dart';
import 'package:fl_clash/views/profiles/panel/software/catalog.dart';
import 'package:fl_clash/views/profiles/panel/terminal.dart';
import 'package:fl_clash/views/profiles/panel_server.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/context_menu.dart';
import '../../helpers/fake_panel.dart';
import 'ops_harness.dart';

const _docker = PanelApp(
  id: 'docker',
  category: 'container',
  service: true,
  installed: true,
  status: 'running',
);
const _codex = PanelApp(
  id: 'codex',
  category: 'ai',
  installed: true,
  open: PanelAppOpen(kind: 'cli', command: 'codex'),
);
const _software = [
  PanelApp(
    id: 'nginx',
    category: 'web',
    service: true,
    installed: true,
    status: 'running',
  ),
  PanelApp(id: 'caddy', category: 'web', service: true, installed: true),
  _docker,
  PanelApp(id: 'vnstat', category: 'tools', service: true, installed: true),
  PanelApp(id: 'iperf3', category: 'tools', installed: true),
  PanelApp(id: 'htop', category: 'tools', installed: true),
  PanelApp(id: 'fail2ban', category: 'tools', service: true, installed: true),
  PanelApp(id: 'claude-code', category: 'ai', installed: true),
  _codex,
  PanelApp(id: panelHermesId, category: 'ai', installed: true),
];

const _osaka = PanelServer(
  id: 'osaka',
  name: 'Osaka',
  url: 'https://osaka.example.com/mintyx',
  fingerprint: fakePanelCertificate,
);

/// The desktop where the app has it: on the page's own navigator, with the
/// escape key going back.
class _InHome extends StatelessWidget {
  const _InHome();

  @override
  Widget build(BuildContext context) {
    return HotKeyManager(
      child: HomeBackScopeContainer(
        child: Navigator(
          onGenerateInitialRoutes: (_, _) => [
            FadePageRoute<void>(
              builder: (_) => const Text(
                'Servers',
                key: GlobalObjectKey(PageLabel.dashboard),
              ),
            ),
            FadePageRoute<void>(
              builder: (_) => PanelServerView(serverId: 'tokyo'),
            ),
          ],
        ),
      ),
    );
  }
}

class _HidingAction extends SystemAction {
  _HidingAction(this.onHide);

  final VoidCallback onHide;

  @override
  void build() {}

  @override
  Future<void> handleClose([bool exit = true]) async => onHide();
}

void main() {
  late FakePanels panels;

  setUp(
    () =>
        panels = FakePanels()
          ..apps = const PanelApps(supported: true, apps: _software),
  );

  String label(String id) => panelAppLabel(currentAppLocalizations, id);

  Finder onDesktop(String label) => find.descendant(
    of: find.byType(PanelDesktopIcons),
    matching: findLabeled(label),
  );

  Finder onDock(String label) =>
      find.descendant(of: find.byType(PanelDock), matching: findLabeled(label));

  Finder inMenu(String label) =>
      find.descendant(of: find.byType(PopupMenu), matching: find.text(label));

  Set<PanelDesktopApp> dots(WidgetTester tester) =>
      tester.widget<PanelDock>(find.byType(PanelDock)).running;

  Set<PanelDesktopApp> spinning(WidgetTester tester) =>
      tester.widget<PanelDesktopIcons>(find.byType(PanelDesktopIcons)).busy;

  Future<void> pumpDesktop(WidgetTester tester, {Widget? page}) => pumpOpsPage(
    tester,
    panels,
    page ?? PanelServerView(serverId: 'tokyo'),
    servers: const [opsServer, _osaka],
    size: const Size(1280, 900),
  );

  Future<void> menuOf(WidgetTester tester, Finder icon) async {
    await rightClick(tester, icon);
    await tester.pumpAndSettle();
  }

  testWidgets('every piece of software opens with a double click and keeps '
      'its dot in the dock until its window closes', (tester) async {
    await pumpDesktop(tester);
    final l = currentAppLocalizations;

    for (final app in _software) {
      final icon = tester.getCenter(onDesktop(label(app.id)));
      await tester.tapAt(icon, kind: PointerDeviceKind.mouse);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(icon, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();

      final software = PanelSoftwareApp(app.id);
      expect(
        tester.widget<PanelWindowView>(frontPanelWindow).window.app,
        software,
      );
      expect(dots(tester), {software});

      Future<void> press(String control) async {
        await tester.tap(
          find.descendant(of: frontPanelWindow, matching: findLabeled(control)),
        );
        await tester.pumpAndSettle();
      }

      await press(l.minimize);
      expect(dots(tester), {software});
      await tester.tap(onDock(label(app.id)));
      await tester.pumpAndSettle();
      await press(l.close);
      expect(dots(tester), isEmpty);
    }
  });

  testWidgets('software is asked about only while its window is open', (
    tester,
  ) async {
    Future<Set<String>> asked() async {
      final from = panels.calls.length;
      await tester.pump(const Duration(seconds: 61));
      await tester.pump(const Duration(seconds: 1));
      return {
        for (final call in panels.calls.skip(from)) call.split(' ').first,
      };
    }

    panels.apps = PanelApps(
      supported: true,
      apps: [
        for (final app in _software)
          app.service ? app.copyWith(status: 'running') : app,
      ],
    );
    await pumpDesktop(tester);
    final desktop = await asked();

    for (final app in _software) {
      await tester.tap(onDock(label(app.id)));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 61));
      await tester.tap(
        find.descendant(
          of: frontPanelWindow,
          matching: findLabeled(currentAppLocalizations.close),
        ),
      );
      await tester.pumpAndSettle();
      expect(await asked(), desktop, reason: app.id);
    }
  });

  testWidgets('an icon\'s menu stops the software and shows it at work', (
    tester,
  ) async {
    await pumpDesktop(tester);
    final l = currentAppLocalizations;

    await menuOf(tester, onDesktop(label('docker')));
    for (final item in [
      l.panelAppOpen,
      l.panelOpenInTerminal,
      l.restart,
      l.panelAppStop,
      l.panelAppUninstall,
    ]) {
      expect(inMenu(item), findsOneWidget, reason: item);
    }
    await tester.tap(inMenu(l.panelAppStop));
    await tester.pumpAndSettle();
    expect(find.text(l.panelAppStopConfirm('Docker')), findsOneWidget);

    final job = PanelAppJob(
      app: 'docker',
      action: 'stop',
      startedAt: DateTime(2026),
    );
    panels.apps = panels.apps.copyWith(job: job);
    await tester.tap(find.widgetWithText(TextButton, l.panelAppStop));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(panels.calls, contains('app docker stop'));
    expect(spinning(tester), {const PanelSoftwareApp('docker')});

    panels.apps = panels.apps.copyWith(job: job.copyWith(state: 'done'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(spinning(tester), isEmpty);
    expect(find.text(l.panelAppDoneStop('Docker')), findsOneWidget);
  });

  testWidgets('a stopped one offers to start instead', (tester) async {
    await pumpDesktop(tester);
    final l = currentAppLocalizations;

    await menuOf(tester, onDock(label('vnstat')));
    expect(inMenu(l.panelAppStop), findsNothing);
    await tester.tap(inMenu(l.panelAppStart));
    await tester.pumpAndSettle();
    expect(panels.calls, contains('app vnstat start'));
  });

  testWidgets('a menu opens the software in a terminal window', (tester) async {
    await pumpDesktop(tester);
    final l = currentAppLocalizations;

    await menuOf(tester, onDesktop(label('codex')));
    expect(inMenu(l.panelAppStart), findsNothing);
    await tester.tap(inMenu(l.panelOpenInTerminal));
    await tester.pumpAndSettle();

    final terminal = tester.widget<PanelTerminalView>(
      find.byType(PanelTerminalView),
    );
    expect(terminal.session?.command, 'codex');
  });

  group('a window with a change not saved', () {
    const guard = PanelSoftwareApp('fail2ban');

    Future<void> press(WidgetTester tester, String control) async {
      await tester.tap(
        find.descendant(of: frontPanelWindow, matching: findLabeled(control)),
      );
      await tester.pumpAndSettle();
    }

    Future<AppLocalizations> change(WidgetTester tester, {Widget? page}) async {
      await pumpDesktop(tester, page: page);
      final l = currentAppLocalizations;
      await tester.tap(onDock(label('fail2ban')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l.settings));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(Chip, l.panelSpanHours(1)));
      await tester.pumpAndSettle();
      return l;
    }

    setUp(
      () => panels.apps = PanelApps(
        supported: true,
        apps: [
          for (final app in _software)
            app.id == 'fail2ban' ? app.copyWith(status: 'running') : app,
        ],
      ),
    );

    testWidgets('asks as it closes, and goes whole once told not to save', (
      tester,
    ) async {
      final l = await change(tester);

      await press(tester, l.close);
      expect(find.text(l.saveChanges), findsOneWidget);
      expect(dots(tester), {guard});
      await tester.tapAt(const Offset(4, 500));
      await tester.pumpAndSettle();
      expect(find.text(l.saveChanges), findsNothing);
      expect(dots(tester), {guard});

      await press(tester, l.close);
      await tester.tap(find.text(l.panelFilesDiscard));
      await tester.pumpAndSettle();
      expect(dots(tester), isEmpty);
      expect(find.byType(PanelWindowView), findsNothing);
      expect(panels.calls, isNot(contains('updateFail2ban')));
    });

    testWidgets('closes once the server took it', (tester) async {
      final l = await change(tester);

      await press(tester, l.close);
      await tester.tap(find.text(l.save).last);
      await tester.pumpAndSettle();
      expect(panels.calls, contains('updateFail2ban'));
      expect(dots(tester), isEmpty);
    });

    testWidgets('asks before another server takes the desktop', (tester) async {
      final l = await change(tester);
      Future<void> switchServer() async {
        await openPanelMenu(tester, 'Tokyo');
        await tester.tap(find.text('Osaka').last);
        await tester.pumpAndSettle();
      }

      await switchServer();
      expect(find.text(l.saveChanges), findsOneWidget);
      await tester.tapAt(const Offset(4, 500));
      await tester.pumpAndSettle();
      expect(find.text('Tokyo'), findsOneWidget);
      expect(dots(tester), {guard});

      await switchServer();
      await tester.tap(find.text(l.panelFilesDiscard));
      await tester.pumpAndSettle();
      await switchServer();
      expect(find.text('Tokyo'), findsNothing);
      expect(find.text('Osaka'), findsOneWidget);
    });

    testWidgets('asks when the escape key goes back', (tester) async {
      final l = await change(tester, page: const _InHome());

      for (final minimized in [false, true]) {
        if (minimized) {
          await press(tester, l.minimize);
        }
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byType(PanelServerView), findsOneWidget);
        expect(find.text(l.saveChanges), findsOneWidget);
        await tester.tapAt(const Offset(4, 500));
        await tester.pumpAndSettle();
      }

      await press(tester, l.close);
      await tester.tap(find.text(l.panelFilesDiscard));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(PanelServerView), findsNothing);
    });
  });

  testWidgets('the escape key closes the sheet in front before it leaves', (
    tester,
  ) async {
    await pumpDesktop(tester, page: const _InHome());
    final l = currentAppLocalizations;
    await tester.tap(onDock(l.panelLines));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(l.panelAddLine));
    await tester.pumpAndSettle();
    expect(find.text('NaiveProxy'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('NaiveProxy'), findsNothing);
    expect(dots(tester), {const PanelFunctionApp(PanelFunction.lines)});

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(PanelServerView), findsNothing);
  });

  testWidgets('the key that closes a window leaves the app up', (tester) async {
    var hidden = 0;
    await pumpDesktop(
      tester,
      page: ProviderScope(
        overrides: [
          systemActionProvider.overrideWith(
            () => _HidingAction(() => hidden++),
          ),
        ],
        child: const _InHome(),
      ),
    );
    await tester.tap(onDock(currentAppLocalizations.panelLines));
    await tester.pumpAndSettle();
    Future<void> closeKey() async {
      final modifier = controlSingleActivator(LogicalKeyboardKey.keyW).meta
          ? LogicalKeyboardKey.metaLeft
          : LogicalKeyboardKey.controlLeft;
      await tester.sendKeyDownEvent(modifier);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyW);
      await tester.sendKeyUpEvent(modifier);
      await tester.pumpAndSettle();
    }

    await closeKey();
    expect(dots(tester), isEmpty);
    expect(hidden, 0);

    await closeKey();
    expect(hidden, 1);
  });

  testWidgets('closing every window leaves the one with a sheet up as it is', (
    tester,
  ) async {
    await pumpDesktop(tester);
    final l = currentAppLocalizations;
    await tester.tap(onDock(l.panelLines));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(l.panelAddLine));
    await tester.pumpAndSettle();
    await tester.tap(onDock(l.panelVisitors));
    await tester.pumpAndSettle();

    await openPanelMenu(tester, l.panelDesktopWindow);
    await tester.tap(find.text(l.closeAllWindows));
    await tester.pumpAndSettle();
    expect(find.text('NaiveProxy'), findsOneWidget);
    expect(dots(tester), {const PanelFunctionApp(PanelFunction.lines)});
  });

  testWidgets('wires not applied are asked about under a page over them', (
    tester,
  ) async {
    panels
      ..lines = const [PanelLine(id: 1, name: 'Main', exitId: 1)]
      ..exits = const [PanelExit(id: 1, name: 'Seattle')];
    await pumpDesktop(tester);
    final l = currentAppLocalizations;
    const graph = PanelFunctionApp(PanelFunction.routeGraph);
    await tester.tap(onDock(l.panelRouteGraph));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(RouteNodeTile, 'Main'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.disconnect));
    await tester.pumpAndSettle();
    expect(find.text(l.panelExitRoutingApply(1)), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(PanelRouteGraphView),
        matching: find.text(l.panelLines),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(PanelLinesTab), findsOneWidget);

    await tester.tap(
      find.descendant(of: frontPanelWindow, matching: findLabeled(l.close)),
    );
    await tester.pumpAndSettle();
    expect(find.text(l.panelExitRoutingLeaveTip), findsOneWidget);
    expect(dots(tester), {graph});

    await tapDialogButton(tester, l.panelExitRoutingDiscard);
    expect(dots(tester), isEmpty);
    expect(panels.calls, isNot(contains('updateRouting')));
  });

  testWidgets('a function\'s menu opens it, and closes it once open', (
    tester,
  ) async {
    await pumpDesktop(tester);
    final l = currentAppLocalizations;
    const lines = PanelFunctionApp(PanelFunction.lines);

    await menuOf(tester, onDock(l.panelLines));
    expect(inMenu(l.close), findsNothing);
    await tester.tap(inMenu(l.panelAppOpen));
    await tester.pumpAndSettle();
    expect(dots(tester), {lines});

    await menuOf(tester, onDock(l.panelLines));
    await tester.tap(inMenu(l.close));
    await tester.pumpAndSettle();
    expect(dots(tester), isEmpty);
  });

  for (final width in [320.0, 375.0]) {
    testWidgets('the app center fits a phone $width wide', (tester) async {
      final opened = <String>[];
      final commands = <String>[];
      await pumpOpsPage(
        tester,
        panels,
        PanelAppsView(
          serverId: 'tokyo',
          onOpenApp: opened.add,
          onOpenTerminal: commands.add,
        ),
        size: Size(width, 2400),
      );
      final l = currentAppLocalizations;
      expect(tester.takeException(), isNull);
      for (final app in _software) {
        final row = tester.getRect(find.text(label(app.id)));
        expect(row.right, lessThan(width));
      }

      await menuOf(tester, find.text(label('codex')));
      await tester.tap(inMenu(l.panelAppOpen));
      await tester.pumpAndSettle();
      expect(opened, ['codex']);

      await menuOf(tester, find.text(label('codex')));
      await tester.tap(inMenu(l.panelOpenInTerminal));
      await tester.pumpAndSettle();
      expect(commands, ['codex']);
    });
  }
}

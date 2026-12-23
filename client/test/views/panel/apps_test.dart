import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/views/profiles/panel/apps.dart';
import 'package:fl_clash/views/profiles/panel/software/catalog.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/context_menu.dart';
import '../../helpers/fake_panel.dart';
import 'ops_harness.dart';

const _nginx = PanelApp(
  id: 'nginx',
  category: 'web',
  ports: [80],
  service: true,
  installed: true,
  version: '1.24.0',
  status: 'running',
);
const _caddy = PanelApp(
  id: 'caddy',
  category: 'web',
  ports: [80],
  service: true,
);
const _docker = PanelApp(
  id: 'docker',
  category: 'container',
  service: true,
  installed: true,
  version: '26.1.5',
  status: 'stopped',
);
const _htop = PanelApp(
  id: 'htop',
  category: 'tools',
  installed: true,
  version: '3.3.0',
);

String label(String id) => panelAppLabel(currentAppLocalizations, id);

void main() {
  late FakePanels panels;

  setUp(() {
    panels = FakePanels()
      ..apps = const PanelApps(
        supported: true,
        apps: [_nginx, _caddy, _docker, _htop],
      );
  });

  Future<void> pumpApps(WidgetTester tester) =>
      pumpOpsPage(tester, panels, const PanelAppsView(serverId: 'tokyo'));

  testWidgets('apps are listed by category with their purpose and status', (
    tester,
  ) async {
    await pumpApps(tester);
    final l = currentAppLocalizations;

    expect(find.text(l.panelAppCategoryWeb), findsOneWidget);
    expect(find.text(l.panelAppCategoryContainer), findsOneWidget);
    expect(find.text(l.panelAppCategoryTools), findsOneWidget);
    expect(find.text(l.running), findsOneWidget);
    expect(find.text(l.panelAppStatusNotInstalled), findsOneWidget);
    expect(find.text(l.panelAppStatusStopped), findsOneWidget);
    expect(find.text(l.panelAppStatusInstalled), findsOneWidget);
    expect(find.text(l.panelAppSource), findsOneWidget);
    expect(panels.calls, contains('apps'));
  });

  testWidgets(
    'software no longer offered stays out of an older panel\'s list',
    (tester) async {
      final retired = panelRetiredApps.first;
      panels.apps = panels.apps.copyWith(
        apps: [
          ...panels.apps.apps,
          PanelApp(id: retired, category: 'ai', installed: true),
        ],
        job: PanelAppJob(
          app: retired,
          action: 'install',
          state: 'failed',
          error: 'exit status 1',
        ),
      );
      await pumpApps(tester);

      expect(find.text(label('nginx')), findsOneWidget);
      expect(find.textContaining(retired), findsNothing);
      expect(
        find.text(currentAppLocalizations.panelAppCategoryAi),
        findsNothing,
      );
      expect(find.text('exit status 1'), findsNothing);
    },
  );

  testWidgets('the agents sit under their own category, named and described', (
    tester,
  ) async {
    panels.apps = panels.apps.copyWith(
      apps: [
        ...panels.apps.apps,
        const PanelApp(id: 'claude-code', category: 'ai'),
        const PanelApp(id: 'codex', category: 'ai'),
        const PanelApp(id: 'hermes-agent', category: 'ai'),
      ],
    );
    await pumpApps(tester);
    final l = currentAppLocalizations;

    for (final (id, purpose, description) in [
      ('claude-code', l.panelAppPurposeCoding, l.panelAppDescClaudeCode),
      ('codex', l.panelAppPurposeCoding, l.panelAppDescCodex),
      (panelHermesId, l.panelAppPurposeChat, l.panelAppDescHermesAgent),
    ]) {
      final label = find.text(l.panelAppLabel(panelAppName(id), purpose));
      await tester.scrollUntilVisible(label, 200);
      expect(find.text(description), findsOneWidget);
      await tester.tap(label);
      await tester.pumpAndSettle();
      expect(find.text(description), findsOneWidget);
      expect(find.text(l.panelAppInstall), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
    expect(find.text(l.panelAppCategoryAi), findsOneWidget);
  });

  testWidgets('software the app dropped is left out though the panel still '
      'lists it', (tester) async {
    panels.apps = panels.apps.copyWith(
      apps: [
        ...panels.apps.apps,
        for (final id in panelRetiredApps) PanelApp(id: id, category: 'ai'),
      ],
    );
    await pumpApps(tester);

    expect(find.text(label('htop')), findsOneWidget);
    for (final id in panelRetiredApps) {
      expect(find.textContaining(id), findsNothing);
    }
    expect(find.text(currentAppLocalizations.panelAppCategoryAi), findsNothing);
  });

  testWidgets('a wide desktop opens an app in a window of its own', (
    tester,
  ) async {
    final opened = <String>[];
    await pumpOpsPage(
      tester,
      panels,
      PanelAppsView(serverId: 'tokyo', onOpenApp: opened.add),
    );

    await tester.tap(find.text(label('nginx')));
    expect(opened, ['nginx']);
  });

  testWidgets('Fail2Ban is named and described among the tools', (
    tester,
  ) async {
    panels.apps = panels.apps.copyWith(
      apps: [
        ...panels.apps.apps,
        const PanelApp(id: 'fail2ban', category: 'tools', service: true),
      ],
    );
    await pumpApps(tester);

    await tester.scrollUntilVisible(find.text(label('fail2ban')), 200);
    await tester.tap(find.text(label('fail2ban')));
    await tester.pumpAndSettle();
    expect(
      find.text(currentAppLocalizations.panelAppDescFail2ban),
      findsOneWidget,
    );
  });

  testWidgets('an install runs as a job whose progress and end are shown', (
    tester,
  ) async {
    await pumpApps(tester);
    final l = currentAppLocalizations;

    await tester.tap(find.text(label('caddy')));
    await tester.pumpAndSettle();
    expect(find.text(l.panelAppDescCaddy), findsOneWidget);

    final started = DateTime.utc(2026, 12, 7, 9);
    panels.apps = panels.apps.copyWith(
      job: PanelAppJob(
        app: 'caddy',
        action: 'install',
        startedAt: started,
        log: const ['Reading package lists...', 'Unpacking caddy'],
      ),
    );
    await tester.tap(find.text(l.panelAppInstall));
    await tester.pump();
    await tester.pump();
    await tester.pump();

    expect(panels.calls, contains('app caddy install'));
    expect(find.text(l.panelAppBusyInstall), findsOneWidget);
    expect(find.text(l.panelInstallBackground), findsOneWidget);
    expect(
      find.text('Reading package lists...\nUnpacking caddy'),
      findsNothing,
    );
    await tester.tap(find.text(l.panelAppLog));
    await tester.pump();
    expect(
      find.text('Reading package lists...\nUnpacking caddy'),
      findsOneWidget,
    );

    panels.apps = PanelApps(
      supported: true,
      apps: [
        _nginx,
        _caddy.copyWith(installed: true, status: 'running', version: '2.6.2'),
        _docker,
        _htop,
      ],
      job: PanelAppJob(
        app: 'caddy',
        action: 'install',
        state: 'done',
        startedAt: started,
        endedAt: started.add(const Duration(seconds: 20)),
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    expect(find.text(l.panelAppDoneInstall('Caddy')), findsWidgets);
    expect(find.text(l.running), findsOneWidget);
  });

  testWidgets('uninstalling asks first and says what is lost', (tester) async {
    await pumpApps(tester);
    final l = currentAppLocalizations;

    await rightClick(tester, find.text(label('docker')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.panelAppUninstall));
    await tester.pumpAndSettle();

    expect(find.text(l.panelAppRemoveConfirm('Docker')), findsOneWidget);
    await tapDialogButton(tester, l.cancel);
    expect(panels.calls, isNot(contains('app docker remove')));

    await rightClick(tester, find.text(label('docker')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.panelAppUninstall));
    await tester.pumpAndSettle();
    await tapDialogButton(tester, l.panelAppUninstall);

    expect(panels.calls, contains('app docker remove'));
  });

  testWidgets('stopping a running app is confirmed on its page', (
    tester,
  ) async {
    await pumpApps(tester);
    final l = currentAppLocalizations;

    await tester.tap(find.text(label('nginx')));
    await tester.pumpAndSettle();
    expect(find.text(l.restart), findsOneWidget);
    expect(find.text(l.panelAppStart), findsNothing);

    await tester.tap(find.text(l.panelAppStop));
    await tester.pumpAndSettle();
    expect(find.text(l.panelAppStopConfirm('Nginx')), findsOneWidget);
    await tapDialogButton(tester, l.panelAppStop);

    expect(panels.calls, contains('app nginx stop'));
  });

  testWidgets('a port another program holds reads as such', (tester) async {
    await pumpApps(tester);
    final l = currentAppLocalizations;
    panels.nextChangeFailure = const PanelException(
      status: 409,
      code: 'conflict',
      message: 'hostapps: port 80 is already in use',
      field: 'port',
    );

    await tester.tap(find.text(label('caddy')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.panelAppInstall));
    await tester.pumpAndSettle();

    expect(find.text(l.panelAppPortTaken(80)), findsOneWidget);
  });

  testWidgets('a server that cannot manage apps says why', (tester) async {
    panels.apps = const PanelApps(reason: 'root', apps: [_caddy, _htop]);
    await pumpApps(tester);
    final l = currentAppLocalizations;

    expect(find.text(l.panelAppUnsupported), findsOneWidget);
    expect(find.text(l.panelAppUnsupportedRoot), findsOneWidget);
    expect(find.text(l.panelAppDescCaddy), findsOneWidget);
    expect(find.text(l.panelAppSource), findsNothing);

    await tester.tap(find.text(label('caddy')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.panelAppInstall));
    await tester.pumpAndSettle();

    expect(panels.calls, isNot(contains('app caddy install')));
  });

  testWidgets('a failed load offers a retry', (tester) async {
    panels.failures[opsServer.name] = const PanelException(
      status: 500,
      code: 'internal',
    );
    await pumpApps(tester);
    final l = currentAppLocalizations;

    expect(find.text(l.panelLoadFailed), findsOneWidget);
    expect(find.text(l.panelInternalError), findsOneWidget);

    panels.failures.clear();
    await tester.tap(find.text(l.retry));
    await tester.pumpAndSettle();

    expect(find.text(label('nginx')), findsOneWidget);
  });
}

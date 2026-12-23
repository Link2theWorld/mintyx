import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/software/catalog.dart';
import 'package:fl_clash/views/profiles/panel/software/window.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_panel.dart';
import '../../helpers/glyph_finders.dart';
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

class _Counter extends StatefulWidget {
  const _Counter();

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  var _count = 0;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => setState(() => _count++),
    child: Text('count $_count'),
  );
}

void main() {
  late FakePanels panels;

  setUp(() => panels = FakePanels());

  void show(PanelApp app, {PanelAppJob? job, bool supported = true}) =>
      panels.apps = PanelApps(
        supported: supported,
        reason: supported ? '' : 'root',
        apps: [app],
        job: job,
      );

  Future<List<String>> pumpWindow(
    WidgetTester tester, {
    PanelApp app = _nginx,
    PanelAppJob? job,
    bool supported = true,
    bool needsRunning = true,
    bool servesCopies = false,
    bool settle = true,
    Size size = const Size(760, 600),
    VoidCallback? onRefresh,
  }) async {
    show(app, job: job, supported: supported);
    final commands = <String>[];
    await pumpOpsPage(
      tester,
      panels,
      PanelSoftwareWindow(
        serverId: 'tokyo',
        appId: app.id,
        needsRunning: needsRunning,
        servesCopies: servesCopies,
        onOpenTerminal: commands.add,
        onRefresh: onRefresh,
        tabs: [
          (label: 'Sites', builder: (_) => const _Counter()),
          (label: 'Log', builder: (_) => const Text('log page')),
        ],
      ),
      size: size,
      settle: settle,
    );
    return commands;
  }

  testWidgets('a running service shows what it is for, its state and its own '
      'tabs, each kept as it was', (tester) async {
    await pumpWindow(tester);
    final l = currentAppLocalizations;

    expect(find.text('Nginx'), findsOneWidget);
    expect(find.text(l.panelAppPurposeWebsite), findsOneWidget);
    expect(find.text(l.panelAppDescNginx), findsOneWidget);
    expect(find.text(l.running), findsOneWidget);
    expect(find.text(l.panelAppStart), findsNothing);

    await tester.tap(find.text('count 0'));
    await tester.pump();
    expect(find.text('log page'), findsNothing);
    await tester.tap(find.text('Log'));
    await tester.pumpAndSettle();
    expect(find.text('log page'), findsOneWidget);
    expect(find.text('count 1'), findsNothing);
    await tester.tap(find.text('Sites'));
    await tester.pumpAndSettle();
    expect(find.text('count 1'), findsOneWidget);
  });

  testWidgets('restarting runs at once and keeps the tabs up, stopping asks '
      'first', (tester) async {
    await pumpWindow(tester);
    final l = currentAppLocalizations;
    show(
      _nginx.copyWith(status: 'stopped'),
      job: PanelAppJob(
        app: 'nginx',
        action: 'restart',
        startedAt: DateTime.utc(2026, 12, 23),
      ),
    );

    await tester.tap(find.text(l.restart));
    await tester.pump();
    await tester.pump();
    await tester.pump();

    expect(panels.calls, contains('app nginx restart'));
    expect(find.text(l.panelAppBusyRestart), findsOneWidget);
    expect(find.text('count 0'), findsOneWidget);

    show(_nginx);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.panelAppStop));
    await tester.pumpAndSettle();
    expect(find.text(l.panelAppStopConfirm('Nginx')), findsOneWidget);
    expect(panels.calls, isNot(contains('app nginx stop')));
  });

  testWidgets('a stopped service offers to start in place of its tabs, unless '
      'they need no service', (tester) async {
    final stopped = _nginx.copyWith(status: 'stopped');
    await pumpWindow(tester, app: stopped);
    final l = currentAppLocalizations;

    expect(find.text('count 0'), findsNothing);
    expect(find.text(l.panelAppNotRunning('Nginx')), findsOneWidget);
    await tester.tap(find.text(l.panelAppStart).last);
    await tester.pumpAndSettle();
    expect(panels.calls, contains('app nginx start'));

    await pumpWindow(tester, app: stopped, needsRunning: false);
    expect(find.text('count 0'), findsOneWidget);
  });

  testWidgets('software that is not there is introduced beside its install '
      'button', (tester) async {
    await pumpWindow(
      tester,
      app: _nginx.copyWith(installed: false, version: '', status: ''),
    );
    final l = currentAppLocalizations;

    expect(find.text(panelAppLabel(l, 'nginx')), findsOneWidget);
    expect(find.text(l.panelAppDescNginx), findsOneWidget);
    expect(find.text(l.panelAppUsesPorts('80')), findsOneWidget);
    expect(find.text('count 0'), findsNothing);
    expect(find.byTooltip(l.more), findsNothing);

    await tester.tap(find.text(l.panelAppInstall));
    await tester.pumpAndSettle();
    expect(panels.calls, contains('app nginx install'));
  });

  testWidgets('an install marks the steps the log shows done', (tester) async {
    PanelAppJob job(List<String> log) =>
        PanelAppJob(app: 'nginx', action: 'install', log: log);
    int done() => find.byGlyph(AppGlyphs.checkCircle).evaluate().length;
    final absent = _nginx.copyWith(installed: false, version: '', status: '');

    await pumpWindow(tester, app: absent, job: job(const []), settle: false);
    await tester.pump(const Duration(milliseconds: 500));
    final l = currentAppLocalizations;
    expect(find.text(l.panelInstallPrepare), findsOneWidget);
    expect(find.text(l.panelAppInstall), findsNothing);
    expect(done(), 0);

    for (final (log, steps) in const [
      ([r'$ dpkg --configure -a'], 0),
      ([r'$ dpkg --configure -a', r'$ apt-get -o A=1 update'], 1),
      ([r'$ apt-get update', r'$ apt-get install -y nginx', 'Unpacking'], 2),
      (['Setting up nginx'], 2),
    ]) {
      show(absent, job: job(log));
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      await tester.pump();
      expect(done(), steps, reason: '$log');
    }
  });

  testWidgets('a failed job says why over its commands, until dismissed', (
    tester,
  ) async {
    await pumpWindow(
      tester,
      app: _nginx.copyWith(installed: false, version: '', status: ''),
      job: PanelAppJob(
        app: 'nginx',
        action: 'install',
        state: 'failed',
        error: 'apt-get install: exit status 100',
        log: const ['E: Unable to locate package nginx'],
        startedAt: DateTime.utc(2026, 12, 23),
      ),
    );
    final l = currentAppLocalizations;

    expect(find.text(l.panelAppFailedInstall('Nginx')), findsOneWidget);
    expect(find.text('apt-get install: exit status 100'), findsOneWidget);
    expect(find.textContaining('Unable to locate'), findsNothing);
    await tester.tap(find.text(l.panelAppLog));
    await tester.pumpAndSettle();
    expect(find.textContaining('Unable to locate'), findsOneWidget);

    await tester.tap(find.byTooltip(l.close));
    await tester.pumpAndSettle();
    expect(find.text(l.panelAppFailedInstall('Nginx')), findsNothing);
    expect(find.text(l.panelAppInstall), findsOneWidget);
  });

  testWidgets('the menu holds the terminal, on the command the software '
      'names, the version and the removal', (tester) async {
    const htop = PanelApp(
      id: 'htop',
      installed: true,
      version: '3.3.0',
      open: PanelAppOpen(kind: 'cli', command: 'htop'),
    );
    var refreshed = 0;
    final commands = await pumpWindow(
      tester,
      app: htop,
      onRefresh: () => refreshed++,
    );
    final l = currentAppLocalizations;

    expect(find.text(l.panelAppStatusInstalled), findsNothing);
    await tester.tap(find.byTooltip(l.more));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.panelOpenInTerminal));
    await tester.pumpAndSettle();
    expect(commands, ['htop']);
    await tester.tap(find.byTooltip(l.refresh));
    await tester.pumpAndSettle();
    expect(refreshed, 1);

    expect(find.text('3.3.0'), findsNothing);
    await tester.tap(find.byTooltip(l.more));
    await tester.pumpAndSettle();
    expect(find.text('3.3.0'), findsOneWidget);
    await tester.tap(find.text(l.panelAppUninstall));
    await tester.pumpAndSettle();
    expect(find.text(l.panelAppRemoveConfirm('htop')), findsOneWidget);
  });

  testWidgets('copies of other accounts are listed, or enough where the tabs '
      'cover them', (tester) async {
    const codex = PanelApp(
      id: 'codex',
      category: 'ai',
      others: [PanelAppCopy(account: 'ops', version: '0.9.0')],
    );
    await pumpWindow(tester, app: codex);
    final l = currentAppLocalizations;
    expect(find.text('ops'), findsOneWidget);
    expect(find.text(l.panelAppInstall), findsOneWidget);
    expect(find.text(l.panelAppSource), findsNothing);

    await pumpWindow(tester, app: codex, servesCopies: true);
    expect(find.text('count 0'), findsOneWidget);
  });

  testWidgets('a server that cannot manage software says why', (tester) async {
    await pumpWindow(tester, supported: false);
    final l = currentAppLocalizations;

    expect(find.text(l.panelAppUnsupported), findsOneWidget);
    expect(find.text(l.panelAppUnsupportedRoot), findsOneWidget);
    expect(find.text(l.panelAppStop), findsNothing);
  });

  testWidgets('a phone keeps everything within its width', (tester) async {
    for (final app in [
      _nginx,
      _nginx.copyWith(status: 'stopped'),
      _nginx.copyWith(installed: false),
    ]) {
      await pumpWindow(tester, app: app, size: const Size(320, 640));
      expect(tester.takeException(), isNull);
      expect(
        find.text(currentAppLocalizations.panelAppDescNginx),
        findsOneWidget,
      );
    }
  });

  testWidgets('a tab tells an older Mintyx from a failure', (tester) async {
    Future<void> pumpContent(Object error) => pumpOpsPage(
      tester,
      panels,
      PanelSoftwareContent<int>(
        serverId: 'tokyo',
        value: AsyncError(error, StackTrace.empty),
        onRetry: () {},
        builder: (value) => Text('$value'),
      ),
    );
    await pumpContent(const PanelException.outdated());
    final l = currentAppLocalizations;
    expect(find.text(l.panelNeedsUpdate), findsOneWidget);
    expect(find.text(l.panelFeatureOutdated), findsOneWidget);

    await pumpContent(const PanelException(status: 500, code: 'internal'));
    expect(find.text(l.panelNeedsUpdate), findsNothing);
    expect(find.text(l.panelLoadFailed), findsOneWidget);
  });

  test('Chinese readers get the purpose first, others the name', () {
    final zh = lookupAppLocalizations(const Locale('zh'));
    final en = lookupAppLocalizations(const Locale('en'));
    expect(panelAppHeading(zh, 'fail2ban').title, zh.panelAppPurposeFail2ban);
    expect(panelAppHeading(zh, 'fail2ban').detail, 'Fail2Ban');
    expect(panelAppHeading(en, 'fail2ban').title, 'Fail2Ban');
    expect(panelAppLabel(zh, 'fail2ban'), '防破解 Fail2Ban');
    expect(panelAppHeading(en, 'grafana'), (title: 'grafana', detail: null));
    expect(panelAppLabel(en, 'grafana'), 'grafana');
  });
}

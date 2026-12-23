import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/software/process_names.dart';
import 'package:fl_clash/views/profiles/panel/software/process_table.dart';
import 'package:fl_clash/views/profiles/panel/software/processes.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_panel.dart';
import '../../helpers/glyph_finders.dart';
import 'ops_harness.dart';

PanelHostProcess _process(
  int pid,
  String name, {
  String? command,
  double cpu = 0,
  int memory = 0,
  String role = '',
}) => PanelHostProcess(
  pid: pid,
  started: pid,
  name: name,
  command: command ?? name,
  cpuPercent: cpu,
  memory: memory,
  role: role,
);

void main() {
  group('names', () {
    test('a program is known by its name, whatever is around it', () {
      PanelProcessKind? kind(String name) =>
          panelProcessKind(_process(1, name));
      expect(kind('python3.11'), PanelProcessKind.script);
      expect(kind('php-fpm8.2'), PanelProcessKind.website);
      expect(kind('apache2'), PanelProcessKind.website);
      expect(kind('postgres: writer'), PanelProcessKind.database);
      expect(kind('(sd-pam)'), PanelProcessKind.login);
      expect(kind('AliYunDun'), PanelProcessKind.hoster);
      expect(kind('xmrig'), PanelProcessKind.miner);
      expect(kind('my-server'), isNull);
      expect(
        panelProcessKind(_process(1, 'core', role: 'xray')),
        PanelProcessKind.proxy,
      );
    });

    test('a script goes by its file', () async {
      final l = await AppLocalizations.delegate.load(const Locale('zh'));
      String title(String name, String command) =>
          panelProcessTitle(l, _process(1, name, command: command));
      expect(title('python3', 'python3 -u /srv/整理照片.py --all'), '整理照片.py');
      expect(title('python3', 'python3 -m http.server'), 'http.server');
      expect(title('python3', 'python3 -c print(1)'), l.panelProcessScript);
      expect(title('bash', '-bash'), l.panelProcessShell);
      expect(title('my-server', '/opt/my-server'), 'my-server');
      expect(
        panelProcessCalled(l, _process(1, 'mariadbd')),
        '${l.panelProcessDatabase} mariadbd',
      );
    });
  });

  group('table', () {
    List<String> order(
      List<PanelHostProcess> processes, {
      PanelProcessSort sort = PanelProcessSort.cpu,
      bool descending = true,
      List<int> before = const [],
      bool held = false,
    }) => [
      for (final row in panelOrderProcesses(
        panelProcessRows(processes, cores: 1),
        sort: sort,
        descending: descending,
        titleOf: (row) => row.process.name,
        before: [for (final pid in before) (pid, pid)],
        held: held,
      ))
        row.process.name,
    ];

    test('a share is of the whole server, and the kernel is one line', () {
      final rows = panelProcessRows([
        _process(1, 'a', cpu: 100),
        _process(2, 'kworker', command: '', cpu: 1, role: 'system'),
        _process(3, 'kswapd0', command: '', cpu: 3, role: 'system'),
      ], cores: 4);
      expect([for (final row in rows) row.cpu], [25, 1]);
      expect([for (final row in rows) row.tasks], [0, 2]);
    });

    test('sorts by any column, either way', () {
      final processes = [
        _process(1, 'b', cpu: 1, memory: 30),
        _process(2, 'C', cpu: 9, memory: 10),
        _process(3, 'a', cpu: 5, memory: 20),
      ];
      expect(order(processes), ['C', 'a', 'b']);
      expect(order(processes, descending: false), ['b', 'a', 'C']);
      expect(order(processes, sort: PanelProcessSort.memory), ['b', 'a', 'C']);
      expect(order(processes, sort: PanelProcessSort.name, descending: false), [
        'a',
        'b',
        'C',
      ]);
    });

    test('a row stays until it is clearly past the next', () {
      final close = [
        _process(1, 'a', cpu: 5),
        _process(2, 'b', cpu: 5.4),
        _process(3, 'c', cpu: 9),
      ];
      expect(order(close, before: [1, 2, 3]), ['c', 'a', 'b']);
      expect(order(close, before: [1, 2, 3], held: true), ['a', 'b', 'c']);
    });

    test('what ended leaves and what is new joins', () {
      final processes = [
        _process(2, 'b', cpu: 4),
        _process(3, 'c', cpu: 1),
        _process(4, 'd', cpu: 8),
      ];
      expect(order(processes, before: [1, 2, 3]), ['d', 'b', 'c']);
      expect(order(processes, before: [1, 2, 3], held: true), ['b', 'c', 'd']);
    });
  });

  group('window', () {
    late FakePanels panels;

    setUp(
      () => panels = FakePanels()
        ..hostHealth = const PanelHostHealth(
          cpus: 2,
          memTotal: 4 << 30,
          memAvailable: 1 << 30,
        )
        ..apps = const PanelApps(
          supported: true,
          apps: [PanelApp(id: 'htop', category: 'tools', installed: true)],
        ),
    );

    Future<void> pumpWindow(
      WidgetTester tester, {
      Size size = const Size(760, 1000),
    }) => pumpOpsPage(
      tester,
      panels,
      PanelProcessesWindow(serverId: 'tokyo', onOpenTerminal: (_) {}),
      size: size,
    );

    Future<void> nextReading(WidgetTester tester) async {
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    }

    Future<void> end(WidgetTester tester, String label) async {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      await tapDialogButton(tester, label);
    }

    testWidgets('works from the panel alone, without htop on the server', (
      tester,
    ) async {
      panels.apps = const PanelApps(
        apps: [PanelApp(id: 'htop', category: 'tools')],
      );
      await pumpWindow(tester);
      final l = currentAppLocalizations;
      expect(find.text(l.panelAppInstall), findsNothing);
      expect(find.text('photoprism'), findsOneWidget);
      expect(find.text(l.panelProcessPhotos), findsOneWidget);
      expect(find.text(l.panelHostCpus(2)), findsOneWidget);
      expect(find.text('75%'), findsOneWidget);
    });

    testWidgets('reads again every three seconds and searches', (tester) async {
      await pumpWindow(tester);
      final l = currentAppLocalizations;
      final before = panels.calls.where((call) => call == 'processes').length;
      await nextReading(tester);
      expect(
        panels.calls.where((call) => call == 'processes').length,
        before + 1,
      );

      await tester.enterText(
        find.byType(EditableText),
        l.panelProcessDatabase.toLowerCase(),
      );
      await tester.pumpAndSettle();
      expect(find.text('mariadbd'), findsOneWidget);
      expect(find.text('photoprism'), findsNothing);
      await tester.enterText(find.byType(EditableText), 'nothing like it');
      await tester.pumpAndSettle();
      expect(find.text(l.noSearchResults), findsOneWidget);
    });

    testWidgets('a head sorts, and turns the order around', (tester) async {
      await pumpWindow(tester);
      final l = currentAppLocalizations;
      bool isOver(String a, String b) =>
          tester.getTopLeft(find.text(a)).dy <
          tester.getTopLeft(find.text(b)).dy;

      expect(isOver('python3', 'photoprism'), isTrue);
      await tester.tap(find.text(l.panelHostMemory).last);
      await tester.pumpAndSettle();
      expect(isOver('photoprism', 'python3'), isTrue);
      await tester.tap(find.text(l.panelHostMemory).last);
      await tester.pumpAndSettle();
      expect(isOver('python3', 'photoprism'), isTrue);
    });

    testWidgets('ends a program after asking', (tester) async {
      await pumpWindow(tester);
      final l = currentAppLocalizations;
      await tester.tap(find.text('photoprism'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l.panelProcessEnd));
      await tester.pumpAndSettle();
      expect(find.text(l.panelProcessEndTip), findsOneWidget);
      await tapDialogButton(tester, l.cancel);
      expect(panels.bodies, isEmpty);

      await end(tester, l.panelProcessEnd);
      expect(panels.bodies['endProcess 2210'], {
        'started': 90211,
        'force': false,
      });
      expect(find.text('photoprism'), findsNothing);
    });

    testWidgets('offers force once a program does not end by itself', (
      tester,
    ) async {
      await pumpWindow(tester);
      final l = currentAppLocalizations;
      final all = panels.processes;
      await tester.tap(find.text('photoprism'));
      await tester.pumpAndSettle();
      final gate = panels.gates['Tokyo processes'] = Completer<void>();
      await tester.tap(find.text(l.panelProcessEnd));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, l.panelProcessEnd));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      panels.processes = all;
      gate.complete();
      panels.gates.clear();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text(l.panelProcessEnding), findsOneWidget);
      expect(find.text(l.panelProcessKill), findsNothing);

      for (var reading = 0; reading < 2; reading++) {
        await tester.pump(const Duration(seconds: 3));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text(l.panelProcessStuck), findsOneWidget);
      await end(tester, l.panelProcessKill);
      expect(panels.bodies['endProcess 2210'], {
        'started': 90211,
        'force': true,
      });
      expect(find.text('photoprism'), findsNothing);
    });

    testWidgets('a program that is gone already counts as ended', (
      tester,
    ) async {
      await pumpWindow(tester);
      final l = currentAppLocalizations;
      await tester.tap(find.text('photoprism'));
      await tester.pumpAndSettle();
      panels.changeFailures['endProcess'] = const PanelException(
        status: 409,
        code: 'conflict',
        field: 'state',
      );
      panels.processes = [
        for (final process in panels.processes)
          if (process.pid != 2210) process,
      ];
      await end(tester, l.panelProcessEnd);
      expect(find.text('photoprism'), findsNothing);
    });

    testWidgets('says why what the server needs cannot be ended', (
      tester,
    ) async {
      await pumpWindow(tester);
      final l = currentAppLocalizations;
      for (final (name, reason) in [
        ('systemd', l.panelProcessKeepSystem),
        ('mintyx', l.panelProcessKeepPanel),
        ('xray', l.panelProcessKeepProxy),
        ('sshd', l.panelProcessKeepSsh),
      ]) {
        await tester.tap(find.text(name));
        await tester.pumpAndSettle();
        expect(find.text(reason), findsOneWidget, reason: name);
        expect(find.text(l.panelProcessEnd), findsNothing);
      }
      expect(find.byGlyph(AppGlyphs.lock), findsNWidgets(5));
    });

    testWidgets('fits a phone', (tester) async {
      await pumpWindow(tester, size: const Size(375, 812));
      await tester.tap(find.text('python3'));
      await tester.pumpAndSettle();
      expect(
        find.text(currentAppLocalizations.panelProcessEnd),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });
}

import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel_admin.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/views/profiles/panel/software/charts.dart';
import 'package:fl_clash/views/profiles/panel/software/docker.dart';
import 'package:fl_clash/views/profiles/panel/software/docker_apps.dart';
import 'package:fl_clash/views/profiles/panel/software/docker_status.dart';
import 'package:fl_clash/views/profiles/panel/software/widgets.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_panel.dart';
import '../../helpers/panel_desk_samples.dart';
import 'ops_harness.dart';

const _installed = PanelApp(
  id: 'docker',
  category: 'container',
  service: true,
  installed: true,
  status: 'running',
);
const _absent = PanelApp(id: 'docker', category: 'container', service: true);

const _blog = '我的博客';
const _photos = '家庭相册';
const _backup = '每周备份';

const _readOnly = PanelException(
  status: 403,
  code: 'forbidden',
  message: 'this token is read-only',
);

void main() {
  late FakePanels panels;

  setUp(() => panels = FakePanels());

  Future<ProviderContainer> pumpDocker(
    WidgetTester tester, {
    PanelApp app = _installed,
    Size size = const Size(760, 600),
    bool settle = true,
  }) {
    panels.apps = PanelApps(supported: true, apps: [app]);
    return pumpOpsPage(
      tester,
      panels,
      PanelDockerWindow(serverId: 'tokyo', onOpenTerminal: (_) {}),
      size: size,
      settle: settle,
    );
  }

  Future<void> showTab(WidgetTester tester, String label) async {
    await tester.tap(find.text(label).first);
    await tester.pumpAndSettle();
  }

  Finder rowOf(String name) =>
      find.ancestor(of: find.text(name), matching: find.byType(ListRow));

  Finder inRow(String name, String tooltip) =>
      find.descendant(of: rowOf(name), matching: find.byTooltip(tooltip));

  Iterable<String> changes() =>
      panels.calls.where((call) => RegExp(r'^docker[- ]').hasMatch(call));

  group('panelDockerState', () {
    PanelDockerState read(String state, String status, [String health = '']) =>
        panelDockerState(
          currentAppLocalizations,
          PanelDockerContainer(
            id: 'x',
            name: 'x',
            state: state,
            status: status,
            health: health,
          ),
        );

    testWidgets('puts Docker wording in the user words', (tester) async {
      await pumpDocker(tester);
      final l = currentAppLocalizations;
      final cases = {
        ('running', 'Up 3 days'): (l.running, l.panelSpanDays(3), false),
        ('running', 'Up About an hour'): (
          l.running,
          l.panelSpanHours(1),
          false,
        ),
        ('running', 'Up Less than a second'): (
          l.running,
          l.panelSpanUnderMinute,
          false,
        ),
        ('exited', 'Exited (0) 2 weeks ago'): (
          l.panelAppStatusStopped,
          l.panelSpanWeeks(2),
          false,
        ),
        ('exited', 'Exited (143) 5 minutes ago'): (
          l.panelAppStatusStopped,
          l.panelSpanMinutes(5),
          false,
        ),
        ('exited', 'Exited (1) 5 minutes ago'): (
          l.panelDockerCrashed,
          l.panelSpanMinutes(5),
          true,
        ),
        ('exited', 'Exited (1) 3 months ago'): (
          l.panelDockerCrashed,
          l.panelSpanMonths(3),
          false,
        ),
      };
      for (final MapEntry(key: (state, status), value: (text, span, bad))
          in cases.entries) {
        final read_ = read(state, status);
        expect(read_.status.text, text, reason: status);
        expect(read_.detail, contains(span), reason: status);
        expect(read_.troubled, bad, reason: status);
      }
      expect(
        read('exited', 'Exited (137) 2 hours ago').detail,
        l.panelDockerKilledFor(l.panelSpanHours(2)),
      );
      expect(
        read('restarting', 'Restarting (2) 4 seconds ago').detail,
        l.panelDockerErrorCode(2),
      );
      expect(read('running', 'Up 2 hours', 'unhealthy').troubled, isTrue);
    });

    testWidgets('falls back to what it was given', (tester) async {
      await pumpDocker(tester);
      final unknown = read('hibernating', 'Zzz 12');
      expect(unknown.status.text, 'hibernating');
      expect(unknown.detail, isEmpty);
      expect(read('running', 'since yesterday').detail, isEmpty);
    });

    test('drops what Compose adds to a name', () {
      String name(String name, String project) => panelDockerName(
        PanelDockerContainer(
          id: '0123456789abcdef',
          name: name,
          project: project,
        ),
      );
      expect(name('blog-web-1', 'blog'), 'web');
      expect(name('blog_web_1', 'blog'), 'web');
      expect(name('blog-web-2', 'blog'), 'blog-web-2');
      expect(name('blog-1', 'blog'), 'blog-1');
      expect(name('', ''), '0123456789ab');
    });
  });

  group('overview', () {
    testWidgets('shows what runs, what it takes and what is wrong', (
      tester,
    ) async {
      await pumpDocker(tester, size: const Size(760, 1000));
      final l = currentAppLocalizations;

      expect(tester.widget<PanelRing>(find.byType(PanelRing)).share, 3 / 4);
      expect(find.text(l.panelDockerTotal(4)), findsOneWidget);
      expect(
        find.text(l.panelDockerCanFree(((684 + 412) << 20).traffic.show)),
        findsOneWidget,
      );
      expect(find.text('46%'), findsOneWidget);
      expect(find.text((640 << 20).traffic.show), findsOneWidget);
      expect(find.text(l.panelDockerUnhealthy), findsOneWidget);

      await tester.tap(find.text(l.panelDockerSeeLog));
      await tester.pumpAndSettle();
      expect(find.textContaining('health check failed'), findsOneWidget);
    });

    testWidgets('waits for the space Docker still counts', (tester) async {
      panels.docker = panels.docker.copyWith(usage: const []);
      await pumpDocker(tester, settle: false);
      await tester.pump(const Duration(milliseconds: 500));
      final l = currentAppLocalizations;
      expect(find.text(l.panelDockerSpaceCounting), findsOneWidget);
      expect(find.byType(PanelDonut), findsNothing);

      panels.docker = PanelDeskSamples.docker();
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(find.byType(PanelDonut), findsOneWidget);
    });

    testWidgets('shows the rest before the slow load arrives', (tester) async {
      final gate = panels.gates['Tokyo docker-stats'] = Completer<void>();
      await pumpDocker(tester, size: const Size(760, 1000), settle: false);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(PanelDonut), findsOneWidget);
      expect(find.text('46%'), findsNothing);
      expect(find.text('…'), findsWidgets);

      gate.complete();
      await tester.pumpAndSettle();
      expect(find.text('46%'), findsOneWidget);
    });

    testWidgets('a failing load leaves the page and can be retried', (
      tester,
    ) async {
      panels.failures['Tokyo docker-stats'] = const PanelException(status: 500);
      await pumpDocker(tester, size: const Size(760, 1000));
      final l = currentAppLocalizations;
      expect(find.byType(PanelDonut), findsOneWidget);
      expect(find.text(l.panelLoadFailed), findsOneWidget);

      final slow = panels.gates['Tokyo docker-stats'] = Completer<void>();
      await tester.pump(const Duration(seconds: 6));
      expect(find.text(l.panelLoadFailed), findsOneWidget);
      slow.complete();

      panels.failures.clear();
      await tester.tap(find.text(l.retry));
      await tester.pumpAndSettle();
      expect(find.text('46%'), findsOneWidget);
    });

    testWidgets('cleans up once it was asked for', (tester) async {
      await pumpDocker(tester);
      final l = currentAppLocalizations;
      await tester.tap(find.text(l.panelDockerClean));
      await tester.pumpAndSettle();
      expect(
        find.text(l.panelDockerCleanConfirm(((684 + 412) << 20).traffic.show)),
        findsOneWidget,
      );
      expect(changes(), isNot(contains('docker-prune')));

      await tapDialogButton(tester, l.panelDockerClean);
      expect(changes(), contains('docker-prune'));
      expect(find.text(l.panelDockerNothingToFree), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
    });
  });

  group('apps', () {
    testWidgets('are listed by the project they came with', (tester) async {
      await pumpDocker(tester, size: const Size(760, 1000));
      final l = currentAppLocalizations;
      await showTab(tester, l.panelApps);

      double top(String text) => tester.getTopLeft(find.text(text)).dy;
      expect(top('博客'), lessThan(top(_blog)));
      expect(top(_blog), lessThan(top(l.other)));
      expect(top(l.other), lessThan(top(_backup)));
      expect(
        find.text(l.panelDockerDownFor(l.panelSpanDays(2))),
        findsOneWidget,
      );
      expect(find.text(l.panelDockerInnerPort(2342)), findsOneWidget);
    });

    testWidgets('open their page in the browser', (tester) async {
      final launch = launchDockerApp;
      addTearDown(() => launchDockerApp = launch);
      final opened = <Uri>[];
      launchDockerApp = (uri) async {
        opened.add(uri);
        return true;
      };
      panels.docker = panels.docker.copyWith(
        containers: [
          panels.docker.containers.first.copyWith(
            ports: const [
              PanelDockerPort(address: '0.0.0.0', host: 8080, container: 80),
              PanelDockerPort(address: '::', host: 9443, container: 443),
              PanelDockerPort(address: '0.0.0.0', host: 3306, container: 3306),
              PanelDockerPort(
                address: '0.0.0.0',
                host: 5353,
                container: 53,
                proto: 'udp',
              ),
              PanelDockerPort(address: '0.0.0.0', host: 8081, container: 81),
            ],
          ),
        ],
      );
      await pumpDocker(tester);
      final l = currentAppLocalizations;
      await showTab(tester, l.panelApps);

      await tester.tap(find.byTooltip(l.panelDockerOpenPort(8080)));
      await tester.tap(find.byTooltip(l.panelDockerOpenPort(9443)));
      expect(opened, [
        Uri.parse('http://tokyo.example.com:8080'),
        Uri.parse('https://tokyo.example.com:9443'),
      ]);
      expect(find.text('${l.portValue(3306)} TCP'), findsOneWidget);
      expect(find.text('${l.portValue(5353)} UDP'), findsOneWidget);
      expect(find.text('+1'), findsOneWidget);
    });

    testWidgets('start and restart at once, and say so meanwhile', (
      tester,
    ) async {
      await pumpDocker(tester, size: const Size(760, 1000));
      final l = currentAppLocalizations;
      await showTab(tester, l.panelApps);
      expect(inRow(_backup, l.panelAppStop), findsNothing);

      final call = 'docker ${PanelDeskSamples.backupId} start';
      final gate = panels.gates['Tokyo $call'] = Completer<void>();
      await tester.tap(inRow(_backup, l.panelAppStart));
      await tester.pump();
      expect(
        find.descendant(
          of: rowOf(_backup),
          matching: find.text(l.panelAppBusyStart),
        ),
        findsOneWidget,
      );
      gate.complete();
      await tester.pumpAndSettle();
      expect(inRow(_backup, l.panelAppStop), findsOneWidget);

      await tester.tap(inRow(_blog, l.restart));
      await tester.pumpAndSettle();
      expect(changes(), contains('docker ${PanelDeskSamples.blogId} restart'));
    });

    testWidgets('stop only after a warning', (tester) async {
      await pumpDocker(tester, size: const Size(760, 1000));
      final l = currentAppLocalizations;
      final call = 'docker ${PanelDeskSamples.blogId} stop';
      await showTab(tester, l.panelApps);

      await tester.tap(inRow(_blog, l.panelAppStop));
      await tester.pumpAndSettle();
      expect(find.text(l.panelDockerStopConfirm(_blog)), findsOneWidget);
      await tapDialogButton(tester, l.cancel);
      expect(changes(), isNot(contains(call)));

      await tester.tap(inRow(_blog, l.panelAppStop));
      await tester.pumpAndSettle();
      await tapDialogButton(tester, l.panelAppStop);
      expect(changes(), contains(call));
      expect(inRow(_blog, l.panelAppStart), findsOneWidget);
    });

    testWidgets('can finish stopping after the window closed', (tester) async {
      await pumpDocker(tester, size: const Size(760, 1000));
      final l = currentAppLocalizations;
      await showTab(tester, l.panelApps);
      final gate =
          panels.gates['Tokyo docker ${PanelDeskSamples.blogId} stop'] =
              Completer<void>();
      await tester.tap(inRow(_blog, l.panelAppStop));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, l.panelAppStop));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpWidget(const SizedBox());

      gate.complete();
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('are stopped before they are deleted', (tester) async {
      await pumpDocker(tester, size: const Size(760, 1000));
      final l = currentAppLocalizations;
      await showTab(tester, l.panelApps);

      await tester.tap(inRow(_photos, l.delete));
      await tester.pumpAndSettle();
      expect(find.text(l.panelDockerDeleteConfirm(_photos)), findsOneWidget);
      await tapDialogButton(tester, l.delete);
      expect(
        changes().where((call) => call.contains(PanelDeskSamples.photosId)),
        [
          'docker ${PanelDeskSamples.photosId} stop',
          'docker-remove ${PanelDeskSamples.photosId}',
        ],
      );
      expect(find.text(_photos), findsNothing);
    });

    testWidgets('one that goes as it stops counts as deleted', (tester) async {
      await pumpDocker(tester, size: const Size(760, 1000));
      final l = currentAppLocalizations;
      await showTab(tester, l.panelApps);
      const gone = PanelException(status: 404, code: 'not_found');
      for (final (name, complaint) in [
        (_photos, findsNothing),
        (_backup, findsOneWidget),
      ]) {
        panels.callFailures['docker-remove'] = gone;
        await tester.tap(inRow(name, l.delete));
        await tester.pumpAndSettle();
        await tapDialogButton(tester, l.delete);
        expect(find.text(panelErrorMessage(gone)), complaint, reason: name);
      }
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
    });

    testWidgets('say when the pairing may only look', (tester) async {
      await pumpDocker(tester, size: const Size(760, 1000));
      final l = currentAppLocalizations;
      await showTab(tester, l.panelApps);
      panels.callFailures['docker'] = _readOnly;
      await tester.tap(inRow(_backup, l.panelAppStart));
      await tester.pumpAndSettle();
      expect(find.text(l.panelReadOnly), findsOneWidget);
      expect(inRow(_backup, l.panelAppStart), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
    });

    testWidgets('show their log', (tester) async {
      await pumpDocker(tester, size: const Size(760, 1000));
      final l = currentAppLocalizations;
      await showTab(tester, l.panelApps);
      await tester.tap(inRow(_backup, l.panelHermesGatewayLog));
      await tester.pumpAndSettle();
      expect(find.byType(PanelLogPane), findsOneWidget);
      expect(find.textContaining('snapshot 4f2a9c1e saved'), findsOneWidget);
    });
  });

  group('packages', () {
    testWidgets('one in use cannot be deleted, one unused can', (tester) async {
      await pumpDocker(tester, size: const Size(760, 1000));
      final l = currentAppLocalizations;
      await showTab(tester, l.panelDockerImages);
      expect(inRow('wordpress:6', l.delete), findsNothing);
      expect(inRow('wordpress:6', l.panelDockerImageInUse), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('photoprism/photoprism:latest')).dy,
        lessThan(tester.getTopLeft(find.text('wordpress:6')).dy),
      );

      final unnamed = l.panelDockerImageUnnamed;
      await tester.tap(inRow(unnamed, l.delete));
      await tester.pumpAndSettle();
      expect(
        find.text(l.panelDockerImageDeleteConfirm(unnamed)),
        findsOneWidget,
      );
      await tapDialogButton(tester, l.delete);
      expect(find.text(unnamed), findsNothing);
    });

    testWidgets('one deleted is busy until the list comes again', (
      tester,
    ) async {
      await pumpDocker(tester, size: const Size(760, 1000));
      final l = currentAppLocalizations;
      await showTab(tester, l.panelDockerImages);
      final unnamed = l.panelDockerImageUnnamed;
      final again = panels.gates['Tokyo docker'] = Completer<void>();
      await tester.tap(inRow(unnamed, l.delete));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, l.delete));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(changes().last, startsWith('docker-image-remove'));
      expect(rowOf(unnamed), findsOneWidget);
      expect(inRow(unnamed, l.delete), findsNothing);

      again.complete();
      await tester.pumpAndSettle();
      expect(find.text(unnamed), findsNothing);
    });

    testWidgets('one another needs says so', (tester) async {
      await pumpDocker(tester, size: const Size(760, 1000));
      final l = currentAppLocalizations;
      await showTab(tester, l.panelDockerImages);
      panels.callFailures['docker-image-remove'] = const PanelException(
        status: 409,
        code: 'conflict',
        field: 'state',
      );
      await tester.tap(inRow(l.panelDockerImageUnnamed, l.delete));
      await tester.pumpAndSettle();
      await tapDialogButton(tester, l.delete);
      expect(find.text(l.panelDockerImageNeeded), findsOneWidget);
      expect(find.text(l.panelDockerImageUnnamed), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
    });
  });

  testWidgets('has something to say when there is nothing', (tester) async {
    panels.docker = panels.docker.copyWith(
      containers: const [],
      images: const [],
    );
    await pumpDocker(tester);
    final l = currentAppLocalizations;
    expect(tester.widget<PanelRing>(find.byType(PanelRing)).share, 0);
    await showTab(tester, l.panelApps);
    expect(find.text(l.panelDockerEmpty), findsOneWidget);
    await showTab(tester, l.panelDockerImages);
    expect(find.text(l.panelDockerImagesEmpty), findsOneWidget);
  });

  testWidgets('shows a Docker its maker installed, without removing it', (
    tester,
  ) async {
    await pumpDocker(tester, app: _absent);
    final l = currentAppLocalizations;
    expect(find.byType(PanelRing), findsOneWidget);
    expect(find.text(l.panelAppInstall), findsNothing);
    await showTab(tester, l.panelApps);
    expect(find.text(_blog), findsOneWidget);
  });

  testWidgets('offers to install a Docker that is not there', (tester) async {
    panels.docker = const PanelDocker(supported: true);
    await pumpDocker(tester, app: _absent);
    final l = currentAppLocalizations;
    expect(find.text(l.panelAppInstall), findsOneWidget);
    expect(find.byType(PanelRing), findsNothing);
  });

  testWidgets('follows Docker being installed and removed', (tester) async {
    panels.docker = const PanelDocker(supported: true);
    final container = await pumpDocker(tester, app: _absent);
    final l = currentAppLocalizations;

    panels.apps = panels.apps.copyWith(apps: [_installed]);
    panels.docker = PanelDeskSamples.docker();
    container.invalidate(panelAppsProvider('tokyo'));
    await tester.pumpAndSettle();
    expect(find.byType(PanelRing), findsOneWidget);

    final gate = panels.gates['Tokyo docker'] = Completer<void>();
    panels.apps = panels.apps.copyWith(apps: [_absent]);
    panels.docker = const PanelDocker(supported: true);
    container.invalidate(panelAppsProvider('tokyo'));
    await tester.pumpAndSettle();
    expect(find.text(l.panelAppInstall), findsOneWidget);
    expect(find.byType(PanelRing), findsNothing);
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text(l.panelAppInstall), findsOneWidget);
  });

  testWidgets('fits a phone in every tab', (tester) async {
    await pumpDocker(tester, size: const Size(375, 812));
    final l = currentAppLocalizations;
    for (final tab in [l.overview, l.panelApps, l.panelDockerImages]) {
      await showTab(tester, tab);
      expect(tester.takeException(), isNull, reason: tab);
    }
    await showTab(tester, l.panelApps);
    await tester.tap(inRow(_blog, l.panelAppStop));
    await tester.pumpAndSettle();
    expect(find.text(l.panelDockerStopConfirm(_blog)), findsOneWidget);
  });
}

import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/common/panel_overview.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/panel_admin.dart';
import 'package:fl_clash/providers/panel_overview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_panel.dart';
import '../helpers/preferences.dart';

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakePanels panels;
  late ProviderContainer container;

  setUp(() async {
    panels = FakePanels();
    await mockPreferences({
      'panel_servers': json.encode([_tokyo, _osaka]),
    });
    final store = FakeSecretStore()
      ..secrets.addAll({_tokyo.id: fakePanelToken, _osaka.id: fakePanelToken});
    container = ProviderContainer(overrides: panels.overrides(store));
    addTearDown(container.dispose);
    await container.read(panelServersProvider.notifier).ensureLoaded();
  });

  test('a panel too old to tell how its host is doing answers nothing, not '
      'a failure; any other failure stays one', () async {
    panels.hostHealths['Osaka'] = const PanelHostHealth(cpus: 4);

    expect(
      await container.read(panelHostHealthProvider(_tokyo.id).future),
      isNull,
    );
    expect(
      (await container.read(panelHostHealthProvider(_osaka.id).future))?.cpus,
      4,
    );

    panels.failures['Osaka'] = const PanelException(
      status: 500,
      code: 'internal',
    );
    container.invalidate(panelHostHealthProvider(_osaka.id));
    await expectLater(
      container.read(panelHostHealthProvider(_osaka.id).future),
      throwsA(isA<PanelException>()),
    );
  });

  test('the summary counts only the servers that answered or failed to, '
      'and a server asked again keeps its last result meanwhile', () async {
    panels.engines['Osaka'] = const PanelEngine(binaryFound: true);
    final gate = panels.gates['Tokyo'] = Completer<void>();
    final summary = container.listen(panelServersSummaryProvider, (_, _) {});
    addTearDown(summary.close);
    await pumpEventQueue();

    expect(container.read(panelServerCheckProvider(_tokyo.id)), isNull);
    expect(summary.read(), (ok: 0, attention: 1));
    expect(
      container.read(panelServerCheckProvider(_osaka.id))!.issues.single.kind,
      PanelServerIssueKind.xrayStopped,
    );

    gate.complete();
    panels.gates.remove('Tokyo');
    await pumpEventQueue();
    expect(summary.read(), (ok: 1, attention: 1));

    final again = panels.gates['Osaka'] = Completer<void>();
    panels.engines.remove('Osaka');
    container.invalidate(panelOverviewProvider(_osaka.id));
    await pumpEventQueue();

    expect(summary.read(), (ok: 1, attention: 1));
    again.complete();
    await pumpEventQueue();
    expect(summary.read(), (ok: 2, attention: 0));
  });

  test('a server whose host or reach check alone fails is still counted, by '
      'what the rest of its answers say', () async {
    const failure = PanelException(status: 500, code: 'internal');
    panels
      ..hostHealths['Tokyo'] = const PanelHostHealth(
        level: 'danger',
        issues: [PanelHostIssue(kind: 'disk', level: 'danger', target: '/')],
      )
      ..failures['Tokyo hostHealth'] = failure
      ..engines['Osaka'] = const PanelEngine(binaryFound: true)
      ..reachStatuses['Osaka'] = const PanelReachStatus(
        enabled: true,
        configured: true,
        targets: [
          PanelReachTarget(lineId: 1, lineName: 'L1', verdict: 'ip_blocked'),
        ],
      )
      ..failures['Osaka reachStatus'] = failure;
    final summary = container.listen(panelServersSummaryProvider, (_, _) {});
    addTearDown(summary.close);
    await pumpEventQueue();

    expect(container.read(panelHostHealthProvider(_tokyo.id)).error, failure);
    final tokyo = container.read(panelServerCheckProvider(_tokyo.id));
    expect(tokyo?.overview, isNotNull);
    expect(tokyo?.issues, isEmpty);
    expect(tokyo?.warnings, isEmpty);
    expect(
      container
          .read(panelServerCheckProvider(_osaka.id))
          ?.issues
          .map((issue) => issue.kind),
      [PanelServerIssueKind.xrayStopped],
    );
    expect(summary.read(), (ok: 1, attention: 1));
  });

  group('a server with a blocked line', () {
    const blocked = PanelReachStatus(
      enabled: true,
      configured: true,
      targets: [
        PanelReachTarget(lineId: 1, lineName: 'L1', verdict: 'port_blocked'),
      ],
    );
    List<PanelServerIssueKind>? kinds() => container
        .read(panelServerCheckProvider(_osaka.id))
        ?.issues
        .map((issue) => issue.kind)
        .toList();

    test('is asked for all it needs at once, and counts only once every '
        'answer is in', () async {
      panels.reachStatuses['Osaka'] = blocked;
      final held = panels.gates['Osaka'] = Completer<void>();
      final summary = container.listen(panelServersSummaryProvider, (_, _) {});
      addTearDown(summary.close);
      await pumpEventQueue();

      expect(
        panels.requests,
        containsAll([
          'Osaka status',
          'Osaka engine',
          'Osaka reachStatus',
          'Osaka hostHealth',
        ]),
      );

      final reach = panels.gates['Osaka reachStatus'] = Completer<void>();
      panels.gates.remove('Osaka');
      held.complete();
      await pumpEventQueue();

      expect(kinds(), isNull);
      expect(summary.read(), (ok: 1, attention: 0));

      reach.complete();
      await pumpEventQueue();
      expect(kinds(), [PanelServerIssueKind.portBlocked]);
      expect(summary.read(), (ok: 1, attention: 1));
    });

    test('back from not answering says so until every answer is in, never '
        'passing for fine', () async {
      panels
        ..reachStatuses['Osaka'] = blocked
        ..failures['Osaka'] = DioException(
          requestOptions: RequestOptions(),
          type: DioExceptionType.connectionTimeout,
        );
      final seen = <({int ok, int attention})>[];
      final summary = container.listen(
        panelServersSummaryProvider,
        (_, next) => seen.add(next),
      );
      addTearDown(summary.close);
      await pumpEventQueue();
      expect(kinds(), [PanelServerIssueKind.unreachable]);

      panels.failures.remove('Osaka');
      final reach = panels.gates['Osaka reachStatus'] = Completer<void>();
      final answered = panels.calls.length;
      container
        ..invalidate(panelOverviewProvider(_osaka.id))
        ..invalidate(panelReachStatusProvider(_osaka.id))
        ..invalidate(panelHostHealthProvider(_osaka.id));
      await pumpEventQueue();

      expect(
        panels.calls.skip(answered),
        unorderedEquals(['status', 'engine', 'hostHealth']),
      );
      expect(kinds(), [PanelServerIssueKind.unreachable]);

      reach.complete();
      await pumpEventQueue();
      expect(kinds(), [PanelServerIssueKind.portBlocked]);
      expect(seen, isNot(contains((ok: 2, attention: 0))));
      expect(summary.read(), (ok: 1, attention: 1));
    });
  });
}

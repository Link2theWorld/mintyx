import 'dart:async';

import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel_desk.dart';
import 'package:fl_clash/views/profiles/panel/software/iperf3.dart';
import 'package:fl_clash/views/profiles/panel/software/iperf3_charts.dart';
import 'package:fl_clash/views/profiles/panel/software/iperf3_gauge.dart';
import 'package:fl_clash/views/profiles/panel/software/iperf3_tester.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_panel.dart';
import 'ops_harness.dart';

const _window = PanelIperf3Window(serverId: 'tokyo');
const _seoul = PanelServer(
  id: 'seoul',
  name: 'Seoul',
  url: 'https://seoul.example.com/mintyx',
  fingerprint: fakePanelCertificate,
);
const _both = [opsServer, _seoul];

PanelIperf3Result _result(double mbps) => PanelIperf3Result(
  bitsPerSecond: mbps * 1e6,
  samples: [
    for (var second = 1; second <= 10; second++)
      PanelIperf3Sample(second: second, bitsPerSecond: mbps * 1e6),
  ],
);

FakePanels _panels() => FakePanels()
  ..apps = const PanelApps(
    supported: true,
    apps: [PanelApp(id: 'iperf3', installed: true)],
  )
  ..iperf3Result = _result(800);

List<String> _tests(FakePanels panels) => [
  for (final request in panels.requests)
    if (request.contains(RegExp('listenIperf3|runIperf3|stopIperf3'))) request,
];

/// Lets both ways of a test pass; the light on the dial never settles.
Future<void> _finish(WidgetTester tester) async {
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.pumpAndSettle();
}

class _Halfway extends PanelSpeedTester {
  _Halfway(super.serverId);

  @override
  PanelSpeedState build() => PanelSpeedState(
    phase: PanelSpeedPhase.testing,
    since: DateTime.now().subtract(const Duration(milliseconds: 6200)),
    record: PanelSpeedRecord(
      target: const PanelSpeedTarget.server('seoul', 'Seoul'),
      at: DateTime.now(),
    ),
  );
}

PanelException _said(String message) =>
    PanelException(status: 502, code: 'tool', message: 'iperf3: $message');

void main() {
  test('The dial gives every range its own stretch', () {
    expect(panelSpeedShare(0), 0);
    expect(panelSpeedShare(10e6), 1 / 8);
    expect(panelSpeedShare(75e6), 2.5 / 8);
    expect(panelSpeedShare(1e9), 6 / 8);
    expect(panelSpeedShare(40e9), 1);
  });

  test('Speeds read as the ones providers advertise', () {
    expect(panelSpeedLabel(3.24e6), '3.2 Mbps');
    expect(panelSpeedLabel(742.4e6), '742 Mbps');
    expect(panelSpeedLabel(2.5e9), '2.50 Gbps');
  });

  testWidgets('Two servers are tested both ways, one after the other', (
    tester,
  ) async {
    final panels = _panels();
    final first = panels.gates['Tokyo runIperf3'] = Completer<void>();
    await pumpOpsPage(tester, panels, _window, servers: _both);
    expect(find.text('Tokyo'), findsOneWidget);
    expect(find.text('Seoul'), findsOneWidget);
    expect(find.text('This uses some data'), findsOneWidget);

    await tester.tap(find.text('Start'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));

    // Nothing is known before the panel answers, so nothing is read out.
    expect(find.text('Testing download'), findsOneWidget);
    expect(
      tester.widget<PanelSpeedGauge>(find.byType(PanelSpeedGauge)).reading,
      isNull,
    );
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('About 7 s left'), findsOneWidget);
    await tester.pump(const Duration(seconds: 8));
    expect(find.text('Almost there'), findsOneWidget);

    first.complete();
    await _finish(tester);

    expect(_tests(panels), [
      'Seoul listenIperf3',
      'Tokyo runIperf3',
      'Seoul stopIperf3',
      'Seoul listenIperf3',
      'Tokyo runIperf3',
      'Seoul stopIperf3',
    ]);
    expect(panels.bodies['runIperf3'], containsPair('reverse', false));
    expect(find.text('Enough for about 100 HD videos at once'), findsOneWidget);
    expect(find.text('Test again'), findsOneWidget);
    // Ten seconds at 800 Mbps, twice.
    expect(find.text('That used about 1.9GB'), findsOneWidget);
    expect(find.text('This uses some data'), findsNothing);
    expect(find.byType(PanelSpeedLines), findsOneWidget);
    expect(find.text('800 Mbps'), findsNWidgets(3));
    // One test alone has nothing to be compared with.
    expect(find.text('Recent tests'), findsNothing);
  });

  testWidgets('Opened again in the middle of a test, the window counts down '
      'from there', (tester) async {
    await pumpOpsPage(
      tester,
      _panels(),
      _window,
      servers: _both,
      settle: false,
      overrides: [
        panelSpeedTesterProvider('tokyo').overrideWith(() => _Halfway('tokyo')),
      ],
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('About 4 s left'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('Almost there'), findsOneWidget);
  });

  testWidgets('The last tests are kept for comparison', (tester) async {
    final panels = _panels();
    await pumpOpsPage(
      tester,
      panels,
      _window,
      servers: _both,
      size: const Size(375, 1600),
    );
    await tester.tap(find.text('Start'));
    await _finish(tester);
    panels.iperf3Result = _result(5);
    await tester.tap(find.text('Test again'));
    await _finish(tester);

    expect(find.text('Recent tests'), findsOneWidget);
    expect(find.text('5.0 Mbps'), findsNWidgets(5));
    expect(find.text('800 Mbps'), findsNWidgets(2));
    expect(find.text('Too slow for an HD video'), findsOneWidget);
  });

  testWidgets('Cancelling lets the other server go and shows no result', (
    tester,
  ) async {
    final panels = _panels();
    final gate = panels.gates['Tokyo runIperf3'] = Completer<void>();
    final container = await pumpOpsPage(
      tester,
      panels,
      _window,
      servers: _both,
    );
    await tester.tap(find.text('Start'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.text('Start'), findsOneWidget);
    expect(_tests(panels).last, 'Seoul stopIperf3');

    // The panel takes one test at a time, so a new one waits for the old.
    await tester.tap(find.text('Start'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Getting ready…'), findsOneWidget);
    expect(
      _tests(panels).where((request) => request == 'Seoul listenIperf3'),
      hasLength(1),
    );
    gate.complete();
    await _finish(tester);
    expect(
      container.read(panelSpeedTesterProvider('tokyo')).history,
      hasLength(1),
    );
  });

  testWidgets('A test begun right after cancelling waits until the other '
      'server has let go', (tester) async {
    final panels = _panels();
    final container = await pumpOpsPage(
      tester,
      panels,
      _window,
      servers: _both,
    );
    PanelSpeedState speed() =>
        container.read(panelSpeedTesterProvider('tokyo'));
    await tester.tap(find.text('Start'));
    while (speed().phase != PanelSpeedPhase.reading) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    final letGo = panels.gates['Seoul stopIperf3'] = Completer<void>();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start'));
    await tester.pump(const Duration(milliseconds: 100));

    // The late answer would end the new wait along with the old one.
    expect(
      _tests(panels).where((request) => request == 'Seoul listenIperf3'),
      hasLength(1),
    );
    letGo.complete();
    await _finish(tester);
    expect(speed().history, hasLength(1));
  });

  testWidgets('An address is tested as it was typed', (tester) async {
    final panels = _panels();
    await pumpOpsPage(tester, panels, _window);
    expect(find.text('There is only this server'), findsOneWidget);

    await tester.tap(find.text('Use an address'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    expect(_tests(panels), isEmpty);

    await tester.enterText(
      find.byType(EditableText).first,
      'speed.example.com',
    );
    await tester.enterText(find.byType(EditableText).last, '5202');
    await tester.tap(find.text('Start'));
    await _finish(tester);

    expect(_tests(panels), ['Tokyo runIperf3', 'Tokyo runIperf3']);
    expect(panels.bodies['runIperf3'], {
      'host': 'speed.example.com',
      'port': 5202,
      'reverse': false,
    });
  });

  testWidgets('A server without iPerf3 gets it from here', (tester) async {
    final panels = _panels();
    var installed = false;
    await pumpOpsPage(
      tester,
      panels,
      _window,
      servers: _both,
      overrides: [
        panelIperf3Provider('seoul').overrideWith(
          (_) async => PanelIperf3(supported: true, installed: installed),
        ),
      ],
    );
    expect(find.text('Seoul has no speed test yet'), findsOneWidget);

    await tester.tap(find.text('Install it there'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Installing on Seoul…'), findsOneWidget);
    installed = true;
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    expect(panels.requests, contains('Seoul app iperf3 install'));
    expect(find.text('Start'), findsOneWidget);
  });

  testWidgets('A server too old for this says so', (tester) async {
    final panels = _panels()
      ..failures['Seoul iperf3'] = const PanelException.outdated();
    await pumpOpsPage(tester, panels, _window, servers: _both);
    expect(find.text('Mintyx on Seoul is too old for this'), findsOneWidget);
    expect(find.text('Start'), findsNothing);
  });

  group('A failure is put in plain words', () {
    final cases = <String, (Exception, String)>{
      'a firewall in the way': (
        _said('unable to connect to server: Connection timed out'),
        'Cannot get through',
      ),
      // A paired server was waiting, so only a firewall turns it away.
      'a refusing firewall': (
        _said('unable to connect to server: Connection refused'),
        'Cannot get through',
      ),
      'another test there': (
        _said('error - the server is busy running a test. try again later'),
        'The other side is busy with another test',
      ),
      'another test here': (
        const PanelException(status: 409, code: 'conflict', field: 'job'),
        'The last test is still finishing',
      ),
      'the same server twice': (
        const PanelException(
          status: 400,
          code: 'invalid',
          field: 'host',
          message: 'host must be another machine, not this server',
        ),
        'That is this same server',
      ),
      'anything else': (
        _said('unexpected end of file'),
        'The test did not finish',
      ),
    };
    for (final MapEntry(key: name, value: (error, title)) in cases.entries) {
      testWidgets(name, (tester) async {
        final panels = _panels()..callFailures['runIperf3'] = error;
        await pumpOpsPage(
          tester,
          panels,
          _window,
          servers: _both,
          size: const Size(375, 900),
        );
        await tester.tap(find.text('Start'));
        await _finish(tester);
        expect(find.text(title), findsOneWidget);
        expect(_tests(panels).last, 'Seoul stopIperf3');

        await tester.tap(find.text('Retry'));
        await _finish(tester);
        expect(find.text('Test again'), findsOneWidget);
      });
    }

    for (final said in const [
      'Connection refused',
      'control socket has closed unexpectedly',
    ]) {
      testWidgets('nobody waiting at an address: $said', (tester) async {
        final panels = _panels()..callFailures['runIperf3'] = _said(said);
        await pumpOpsPage(tester, panels, _window);
        await tester.tap(find.text('Use an address'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(EditableText).first, '203.0.113.7');
        await tester.tap(find.text('Start'));
        await _finish(tester);
        expect(find.text('Nobody is waiting there'), findsOneWidget);
      });
    }

    testWidgets('the other panel out of reach', (tester) async {
      final panels = _panels()
        ..callFailures['listenIperf3'] = const PanelException(status: 403);
      await pumpOpsPage(tester, panels, _window, servers: _both);
      await tester.tap(find.text('Start'));
      await _finish(tester);
      expect(find.text('The test did not finish'), findsOneWidget);
      expect(find.textContaining('Seoul: '), findsOneWidget);
    });
  });

  testWidgets('A failed upload keeps the download it had measured', (
    tester,
  ) async {
    final panels = _panels();
    final container = await pumpOpsPage(
      tester,
      panels,
      _window,
      servers: _both,
    );
    await tester.tap(find.text('Start'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    panels.callFailures['runIperf3'] = _said('Connection timed out');
    await _finish(tester);

    expect(find.text('Cannot get through'), findsOneWidget);
    expect(find.text('800 Mbps'), findsOneWidget);
    final record = container
        .read(panelSpeedTesterProvider('tokyo'))
        .history
        .single;
    expect(record.down, isNotNull);
    expect(record.up, isNull);
  });
}

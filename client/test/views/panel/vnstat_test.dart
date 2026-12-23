import 'dart:convert';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/views/profiles/panel/software/charts.dart';
import 'package:fl_clash/views/profiles/panel/software/vnstat.dart';
import 'package:fl_clash/views/profiles/panel/software/vnstat_usage.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_panel.dart';
import '../../helpers/panel_desk_samples.dart';
import 'ops_harness.dart';

const _gb = 1 << 30;
const _window = PanelVnstatWindow(serverId: 'tokyo');
const _planKey = 'panel_traffic_plan.tokyo';

/// A slot of a server whose clock is eight hours behind UTC.
PanelTrafficSlot _slot(DateTime serverTime, int rx, [int tx = 0]) =>
    PanelTrafficSlot(
      at: serverTime.add(const Duration(hours: 8)),
      serverTime: serverTime,
      rx: rx,
      tx: tx,
    );

FakePanels _panels(PanelVnstat vnstat) => FakePanels()
  ..apps = const PanelApps(
    supported: true,
    apps: [
      PanelApp(id: 'vnstat', service: true, installed: true, status: 'running'),
    ],
  )
  ..vnstat = vnstat;

PanelVnstat _recent() => PanelDeskSamples.vnstat(
  until: DateTime.now().toUtc().subtract(const Duration(hours: 8)),
);

void main() {
  test('Network interfaces are sorted by what they are for', () {
    const kinds = {
      'eth0': PanelNicKind.internet,
      'ens3': PanelNicKind.internet,
      'enp1s0': PanelNicKind.internet,
      'venet0': PanelNicKind.internet,
      'docker0': PanelNicKind.docker,
      'br-0123456789ab': PanelNicKind.docker,
      'veth12ab': PanelNicKind.docker,
      'tun0': PanelNicKind.tunnel,
      'wg0': PanelNicKind.tunnel,
      'tailscale0': PanelNicKind.tunnel,
      'virbr0': PanelNicKind.virtual,
      'dummy0': PanelNicKind.other,
    };
    for (final MapEntry(key: name, value: kind) in kinds.entries) {
      expect(panelNicKind(name), kind, reason: name);
    }
  });

  test('History follows the clock of the server, with its gaps filled', () {
    final traffic = PanelTraffic(
      PanelTrafficInterface(
        name: 'eth0',
        hours: [
          _slot(DateTime.utc(2026, 12, 23, 1), 5),
          _slot(DateTime.utc(2026, 12, 23, 6), 7, 2),
        ],
        days: [_slot(DateTime.utc(2026, 12, 23), 12, 2)],
        months: [
          _slot(DateTime.utc(2026, 1), 1),
          _slot(DateTime.utc(2026, 12), 90, 10),
        ],
      ),
      DateTime.utc(2026, 12, 23, 16, 30),
    );

    expect(traffic.now, DateTime.utc(2026, 12, 23, 8, 30));
    expect(traffic.hours, hasLength(24));
    expect(traffic.hours.first.at, DateTime.utc(2026, 12, 22, 9));
    expect(traffic.hours.last, (
      at: DateTime.utc(2026, 12, 23, 8),
      rx: 0,
      tx: 0,
    ));
    expect(traffic.hours[21].rx, 7);
    expect(traffic.days, hasLength(30));
    expect(traffic.today.tx, 2);
    expect(traffic.months, hasLength(12));
    expect(traffic.months.first.rx, 1);
    expect(traffic.month.tx, 10);
  });

  group('A plan', () {
    PanelTraffic trafficAt(DateTime serverNow, {int days = 30}) => PanelTraffic(
      PanelTrafficInterface(
        name: 'eth0',
        days: [
          for (var i = days - 1; i >= 0; i--)
            _slot(
              DateTime.utc(serverNow.year, serverNow.month, serverNow.day - i),
              10 * _gb,
              5 * _gb,
            ),
        ],
        months: [
          if (days == 30)
            _slot(DateTime.utc(serverNow.year, serverNow.month - 1), _gb),
          _slot(
            DateTime.utc(serverNow.year, serverNow.month),
            200 * _gb,
            100 * _gb,
          ),
        ],
      ),
      serverNow.add(const Duration(hours: 8)),
    );

    test('resets on the last day of a month too short for its day', () {
      const plan = PanelTrafficPlan(limitGb: 1, resetDay: 31);
      expect(plan.periodAt(DateTime.utc(2027, 2, 10)), (
        start: DateTime.utc(2027, 1, 31),
        end: DateTime.utc(2027, 2, 28),
      ));
      expect(plan.periodAt(DateTime.utc(2027, 2, 28)), (
        start: DateTime.utc(2027, 2, 28),
        end: DateTime.utc(2027, 3, 31),
      ));
    });

    test('adds up the days since it was last reset', () {
      final use = trafficAt(
        DateTime.utc(2026, 12, 24, 12),
      ).useOf(const PanelTrafficPlan(limitGb: 1000, resetDay: 15));
      expect(use.used, 150 * _gb);
      expect(use.guessed, isFalse);
      expect(use.resetsAt, DateTime.utc(2027, 1, 15));
      expect(use.runsOut, isNull);
      expect(use.since, isNull);
    });

    test('counts upload alone where that is all the provider counts', () {
      final use = trafficAt(DateTime.utc(2026, 12, 24, 12)).useOf(
        const PanelTrafficPlan(limitGb: 1000, resetDay: 15, uploadOnly: true),
      );
      expect(use.used, 50 * _gb);
    });

    test('takes the month as a whole when it resets on the first', () {
      final use = trafficAt(
        DateTime.utc(2026, 12, 21),
      ).useOf(const PanelTrafficPlan(limitGb: 375));
      expect(use.used, 300 * _gb);
      expect(use.runsOut, DateTime.utc(2026, 12, 26));
    });

    test('tells from when it was counted if that is less than all of it', () {
      final use = trafficAt(
        DateTime.utc(2026, 12, 23, 12),
        days: 3,
      ).useOf(const PanelTrafficPlan(limitGb: 1000, resetDay: 15));
      expect(use.since, DateTime.utc(2026, 12, 21));
    });

    test('has the first of its 31 days filled in from the month', () {
      PanelTrafficPlanUse useWith(int days) => PanelTraffic(
        PanelTrafficInterface(
          name: 'eth0',
          days: [
            for (var i = days - 1; i >= 0; i--)
              _slot(DateTime.utc(2027, 1, 14 - i), 10 * _gb, 5 * _gb),
          ],
          months: [
            _slot(DateTime.utc(2026, 12), 310 * _gb, 155 * _gb),
            _slot(DateTime.utc(2027), 140 * _gb, 70 * _gb),
          ],
        ),
        DateTime.utc(2027, 1, 14, 20),
      ).useOf(const PanelTrafficPlan(limitGb: 1000, resetDay: 15));

      final guessed = useWith(30);
      expect(guessed.used, 465 * _gb);
      expect(guessed.guessed, isTrue);
      final listed = useWith(31);
      expect(listed.used, 465 * _gb);
      expect(listed.guessed, isFalse);
    });

    test('is read back as it was stored, and not from anything else', () {
      const plan = PanelTrafficPlan(
        limitGb: 2048,
        resetDay: 9,
        uploadOnly: true,
      );
      final json =
          jsonDecode(jsonEncode(plan.toJson())) as Map<String, dynamic>;
      final read = PanelTrafficPlan.fromJson(json)!;
      expect(read.toJson(), plan.toJson());
      expect(PanelTrafficPlan.fromJson({'limitGb': 0, 'resetDay': 1}), isNull);
      expect(PanelTrafficPlan.fromJson({'limitGb': 1, 'resetDay': 32}), isNull);
      expect(PanelTrafficPlan.fromJson(null), isNull);
    });
  });

  test('A month is forecast from its pace once a day of it is known', () {
    PanelTraffic on(DateTime serverNow) => PanelTraffic(
      PanelTrafficInterface(
        name: 'eth0',
        months: [
          _slot(DateTime.utc(2026, 3), _gb),
          _slot(DateTime.utc(2026, 4), 100 * _gb),
        ],
        days: [_slot(DateTime.utc(2026, 4), 100 * _gb)],
      ),
      serverNow.add(const Duration(hours: 8)),
    );
    expect(on(DateTime.utc(2026, 4, 1, 20)).monthForecast, isNull);
    expect(on(DateTime.utc(2026, 4, 11)).monthForecast, 300 * _gb);
  });

  testWidgets('The bars switch between hours, days and months', (tester) async {
    await pumpOpsPage(tester, _panels(_recent()), _window);

    int bars() =>
        tester.widget<PanelBarChart>(find.byType(PanelBarChart)).bars.length;
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('All time'), findsOneWidget);
    expect(bars(), 30);
    // One interface leaves nothing to pick.
    expect(find.text('eth0'), findsNothing);

    await tester.tap(find.text('24 hours'));
    await tester.pumpAndSettle();
    expect(bars(), 24);

    await tester.tap(find.text('12 months'));
    await tester.pumpAndSettle();
    expect(bars(), 12);
  });

  testWidgets('Another interface can be picked by what it is for', (
    tester,
  ) async {
    final vnstat = _recent();
    await pumpOpsPage(
      tester,
      _panels(
        vnstat.copyWith(
          interfaces: [
            const PanelTrafficInterface(name: 'docker0', rx: 9 << 40),
            ...vnstat.interfaces,
          ],
        ),
      ),
      _window,
    );
    expect(find.text('Internet connection'), findsOneWidget);
    expect(find.text('Enter plan'), findsOneWidget);

    await tester.tap(find.text('Internet connection'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Inside Docker'));
    await tester.pumpAndSettle();

    expect(find.text('docker0'), findsOneWidget);
    expect(find.text('9TB'), findsOneWidget);
    expect(find.text('Enter plan'), findsNothing);
  });

  testWidgets('A plan is kept on this device and shows what is left', (
    tester,
  ) async {
    await pumpOpsPage(tester, _panels(_recent()), _window);

    await tester.tap(find.text('Enter plan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(await preferences.getPanelTrafficPlan('tokyo'), isNull);

    await tester.enterText(find.byType(EditableText).first, '3');
    await tester.enterText(find.byType(EditableText).last, '7');
    await tester.tap(find.text('Upload only'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(await preferences.getPanelTrafficPlan('tokyo'), {
      'limitGb': 3072.0,
      'resetDay': 7,
      'uploadOnly': true,
    });
    expect(find.text('Enter plan'), findsNothing);
    expect(find.byType(PanelRing), findsOneWidget);
    expect(find.text('left'), findsOneWidget);
  });

  testWidgets('A use with a guessed day in it is said to be about right', (
    tester,
  ) async {
    final real = DateTime.now().toUtc();
    PanelTrafficSlot at(DateTime serverTime) => PanelTrafficSlot(
      at: real,
      serverTime: serverTime,
      rx: serverTime.day == 1 ? 310 * _gb : 10 * _gb,
    );
    await pumpOpsPage(
      tester,
      _panels(
        PanelVnstat(
          supported: true,
          installed: true,
          running: true,
          interfaces: [
            PanelTrafficInterface(
              name: 'eth0',
              rx: _gb,
              days: [
                for (var i = 29; i >= 0; i--) at(DateTime.utc(2027, 1, 14 - i)),
              ],
              months: [at(DateTime.utc(2026, 12)), at(DateTime.utc(2027))],
            ),
          ],
        ),
      ),
      _window,
      preferenceValues: const {_planKey: '{"limitGb":1000,"resetDay":15}'},
    );
    expect(
      find.textContaining(RegExp(r'^About \S+ of 1000GB$')),
      findsOneWidget,
    );
  });

  testWidgets('A plan that is used up says so, and can be removed', (
    tester,
  ) async {
    await pumpOpsPage(
      tester,
      _panels(_recent()),
      _window,
      preferenceValues: const {_planKey: '{"limitGb":10,"resetDay":1}'},
    );
    expect(find.text('over'), findsOneWidget);
    expect(find.text('The plan is used up'), findsOneWidget);

    await tester.tap(find.byTooltip('Edit'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();

    expect(find.text('Enter plan'), findsOneWidget);
    expect(await preferences.getPanelTrafficPlan('tokyo'), isNull);
  });

  testWidgets('Removing the server forgets its plan', (tester) async {
    final container = await pumpOpsPage(
      tester,
      _panels(_recent()),
      const SizedBox(),
      preferenceValues: const {_planKey: '{"limitGb":10,"resetDay":1}'},
    );
    expect(await preferences.getPanelTrafficPlan('tokyo'), isNotNull);
    await container.read(panelActionsProvider.notifier).remove(opsServer);
    expect(await preferences.getPanelTrafficPlan('tokyo'), isNull);
  });

  testWidgets('Just installed, it says when the numbers come', (tester) async {
    await pumpOpsPage(
      tester,
      _panels(
        const PanelVnstat(supported: true, installed: true, running: true),
      ),
      _window,
    );
    expect(find.text('Getting ready to count'), findsOneWidget);
    expect(find.byType(PanelBarChart), findsNothing);
  });

  testWidgets('Stopped, it keeps showing what it had counted', (tester) async {
    await pumpOpsPage(
      tester,
      _panels(_recent().copyWith(running: false)),
      _window,
      size: const Size(375, 1200),
    );
    expect(find.text('Stopped, so new traffic is not counted'), findsOneWidget);
    expect(find.byType(PanelBarChart), findsOneWidget);
  });
}

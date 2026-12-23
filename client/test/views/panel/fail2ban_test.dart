import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/fingerprint.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/software/fail2ban.dart';
import 'package:fl_clash/views/profiles/panel/software/fail2ban_rules.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_panel.dart';
import '../../helpers/glyph_finders.dart';
import 'ops_harness.dart';

const _mine = '203.0.113.88';

void main() {
  group('rules', () {
    const settings = PanelFail2banSettings();

    test('a span reads in the largest unit that fits it whole', () async {
      final l = await AppLocalizations.delegate.load(const Locale('zh'));
      expect(panelSpan(l, 45), '45 秒');
      expect(panelSpan(l, 100), '100 秒');
      expect(panelSpan(l, 5400), '90 分钟');
      expect(panelSpan(l, 7200), '2 小时');
      expect(panelSpan(l, 86400 * 30), '30 天');
      expect(panelBanRuleText(l, settings), '10 分钟内输错 5 次密码，就挡住 10 分钟');
      expect(
        panelBanRuleText(l, settings.copyWith(banTimeSec: panelBanForever)),
        '10 分钟内输错 5 次密码，就一直挡住',
      );
    });

    test('a slider stands where the server is, set by hand or not', () {
      expect(panelBanStopsWith(panelBanWindowStops, 600), panelBanWindowStops);
      expect(panelBanStopsWith([60, 120, 300], 200), [60, 120, 200, 300]);
    });

    test('the same rule in another order is no change, the port is apart', () {
      const saved = PanelFail2banSettings(
        ignore: ['10.0.0.0/8', '203.0.113.5'],
        port: '22',
      );
      expect(
        isSamePanelBanRule(
          saved,
          saved.copyWith(ignore: ['203.0.113.5', '10.0.0.0/8'], port: '2222'),
        ),
        isTrue,
      );
      expect(isSamePanelBanRule(saved, saved.copyWith(maxRetry: 6)), isFalse);
      expect(isSamePanelBanRule(saved, saved.copyWith(ignore: [])), isFalse);
    });

    test('an address is covered by itself and by a block around it', () {
      const allowed = ['10.0.0.0/8', '203.0.113.5', 'not an address'];
      expect(panelBanAllows(allowed, '10.4.2.1'), isTrue);
      expect(panelBanAllows(allowed, '203.0.113.5'), isTrue);
      expect(panelBanAllows(allowed, '203.0.113.6'), isFalse);
      expect(panelBanAllows(allowed, '10.0.0.0/7'), isFalse);
      expect(panelBanAllows(['2001:db8::/32'], '2001:db8::1'), isTrue);
      expect(isPanelBanAddress('example.com'), isFalse);
      expect(isPanelBanAddress('fe80::1%eth0'), isFalse);
      expect(isPanelBanAddress('10.0.0.0/33'), isFalse);
    });

    test("SSH's ports come from the server before the pairing", () {
      const network = PanelHostNetwork(
        firewall: PanelFirewall(
          ports: [
            PanelFirewallPort(from: 80, to: 80),
            PanelFirewallPort(from: 2222, to: 2222, lockedBy: 'ssh'),
          ],
        ),
      );
      expect(panelSshPorts(network, 22022), {2222});
      expect(panelSshPorts(const PanelHostNetwork(), 22022), {22022});
      expect(panelSshPorts(null, null), isEmpty);
    });

    test('a port is guarded by name, by range, and unknown when unread', () {
      expect(panelUnguardedPorts('22', {22, 2222}), {2222});
      expect(panelUnguardedPorts('80,2000:3000', {2222}), isEmpty);
      expect(panelUnguardedPorts('', {2222}), isEmpty);
      expect(panelUnguardedPorts('http', {22}), {22});
    });

    test('a missing port joins the guarded ones while they fit', () {
      expect(panelGuardedPortsWith('22', {2222}), '22,2222');
      expect(panelGuardedPortsWith('http, 8000:9000', {22}), '8000:9000,22');
      expect(
        panelGuardedPortsWith([for (var i = 1; i < 16; i++) i].join(','), {22}),
        '22',
      );
    });
  });

  group('window', () {
    late FakePanels panels;

    setUp(() {
      final now = DateTime.now();
      panels = FakePanels()
        ..apps = const PanelApps(
          supported: true,
          apps: [
            PanelApp(
              id: 'fail2ban',
              category: 'tools',
              service: true,
              installed: true,
              status: 'running',
            ),
          ],
        )
        ..attackers = const [
          PanelAttacker(ip: '203.0.113.7', country: 'NL', lookedUp: true),
        ];
      panels.fail2ban = panels.fail2ban.copyWith(
        addresses: [
          PanelBannedAddress(
            ip: '203.0.113.7',
            since: now,
            until: now.add(const Duration(hours: 5, seconds: 30)),
          ),
          PanelBannedAddress(ip: '198.51.100.61', since: now),
          const PanelBannedAddress(ip: '2001:db8::bad:1'),
        ],
      );
    });

    Future<void> pumpTab(
      WidgetTester tester,
      String Function(AppLocalizations l) tab, {
      String? mine,
    }) async {
      await pumpOpsPage(
        tester,
        panels,
        PanelFail2banWindow(serverId: 'tokyo', onOpenTerminal: (_) {}),
        size: const Size(760, 1200),
        overrides: [
          fingerprintExitInfoProvider.overrideWithValue(
            mine == null ? null : IpInfo(ip: mine, countryCode: 'JP'),
          ),
        ],
      );
      await tester.tap(find.text(tab(currentAppLocalizations)));
      await tester.pumpAndSettle();
    }

    Future<void> save(WidgetTester tester) async {
      await tester.tap(find.text(currentAppLocalizations.save));
      await tester.pumpAndSettle();
    }

    PanelFail2banSettings sent() => PanelFail2banSettings.fromJson(
      panels.bodies['updateFail2ban']! as Map<String, Object?>,
    );

    testWidgets('says it guards, by which rule, and what it caught', (
      tester,
    ) async {
      await pumpTab(tester, (l) => l.overview);
      final l = currentAppLocalizations;

      expect(find.text(l.panelBanOn), findsOneWidget);
      expect(
        find.text(panelBanRuleText(l, panels.fail2ban.settings)),
        findsOneWidget,
      );
      expect(find.text('214'), findsOneWidget);
      expect(find.text('1892'), findsOneWidget);
      expect(find.text(l.panelBanDaily), findsOneWidget);
      expect(find.text(l.panelBanPort), findsNothing);
    });

    testWidgets('says so while it runs without watching SSH', (tester) async {
      panels.fail2ban = const PanelFail2ban(supported: true, installed: true);
      await pumpTab(tester, (l) => l.overview);
      expect(find.text(currentAppLocalizations.panelBanOff), findsOneWidget);
      expect(find.text(currentAppLocalizations.panelBanOn), findsNothing);
    });

    testWidgets('lists who is blocked, where from and until when, and lets '
        'one in', (tester) async {
      await pumpTab(tester, (l) => l.panelBanList);
      final l = currentAppLocalizations;

      expect(find.text('Netherlands'), findsOneWidget);
      expect(
        find.text(l.panelBanUntil(l.panelHostUptimeHours(5, 0))),
        findsOneWidget,
      );
      expect(find.text(l.panelBanUntilForever), findsOneWidget);
      expect(find.byGlyph(AppGlyphs.clock), findsNWidgets(2));

      await tester.tap(find.text(l.panelBanRelease).first);
      await tester.pumpAndSettle();
      expect(panels.bodies['unban'], {'ip': '203.0.113.7'});
      expect(find.text('203.0.113.7'), findsNothing);
      expect(find.text('198.51.100.61'), findsOneWidget);
    });

    testWidgets('a block that ran out waits for a list already on its way', (
      tester,
    ) async {
      final now = DateTime.now();
      panels.fail2ban = panels.fail2ban.copyWith(
        addresses: [
          PanelBannedAddress(
            ip: '203.0.113.7',
            since: now.subtract(const Duration(hours: 1)),
            until: now.subtract(const Duration(minutes: 1)),
          ),
        ],
      );
      await pumpTab(tester, (l) => l.overview);
      final gate = panels.gates['Tokyo fail2ban'] = Completer<void>();
      int reads() =>
          panels.requests.where((read) => read == 'Tokyo fail2ban').length;
      final before = reads();
      await tester.pump(const Duration(seconds: 30));
      expect(reads(), before + 1);

      await tester.tap(find.text(currentAppLocalizations.panelBanList));
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      expect(reads(), before + 1);
      gate.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('says that nobody is blocked', (tester) async {
      panels.fail2ban = panels.fail2ban.copyWith(addresses: []);
      await pumpTab(tester, (l) => l.panelBanList);
      expect(
        find.text(currentAppLocalizations.panelBanListEmpty),
        findsOneWidget,
      );
    });

    testWidgets('a change waits for save, and undo takes it back', (
      tester,
    ) async {
      await pumpTab(tester, (l) => l.settings);
      final l = currentAppLocalizations;
      expect(find.text(l.save), findsNothing);

      await tester.tap(find.widgetWithText(Chip, l.panelSpanDays(1)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l.undo));
      await tester.pumpAndSettle();
      expect(find.text(l.save), findsNothing);
      expect(panels.calls, isNot(contains('updateFail2ban')));

      await tester.tap(find.widgetWithText(Chip, l.panelSpanHours(1)));
      await tester.pumpAndSettle();
      await save(tester);
      expect(sent().banTimeSec, 3600);
      expect(sent().maxRetry, 5);
      expect(find.text(l.save), findsNothing);
    });

    testWidgets('the choices are held while the server changes them', (
      tester,
    ) async {
      await pumpTab(tester, (l) => l.settings);
      final l = currentAppLocalizations;
      final gate = panels.gates['Tokyo updateFail2ban'] = Completer<void>();
      await tester.tap(find.widgetWithText(Chip, l.panelSpanHours(1)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l.save));
      await tester.pump();

      expect(find.text(l.panelBanSaving), findsOneWidget);
      for (final slider in tester.widgetList<Slider>(find.byType(Slider))) {
        expect(slider.onChanged, isNull);
      }
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.text(l.panelBanSaving), findsNothing);
    });

    testWidgets('blocking for good warns until the own address is safe', (
      tester,
    ) async {
      await pumpTab(tester, (l) => l.settings, mine: _mine);
      final l = currentAppLocalizations;
      expect(find.text(l.panelBanForeverTip), findsNothing);

      await tester.tap(find.widgetWithText(Chip, l.panelBanForever));
      await tester.pumpAndSettle();
      expect(find.text(l.panelBanForeverTip), findsOneWidget);

      await tester.tap(find.text(l.panelBanAddMine));
      await tester.pumpAndSettle();
      expect(find.text(l.panelBanForeverTip), findsNothing);
      expect(find.text(l.panelBanAddMine), findsNothing);

      await save(tester);
      expect(sent().banTimeSec, panelBanForever);
      expect(sent().ignore, ['198.51.100.4', _mine]);
    });

    testWidgets('only an address goes on the list, and only once', (
      tester,
    ) async {
      await pumpTab(tester, (l) => l.settings);
      final l = currentAppLocalizations;
      expect(find.text(l.panelBanAddMine), findsNothing);

      await tester.tap(find.text(l.panelBanAddAddress));
      await tester.pumpAndSettle();
      Future<void> enter(String text) async {
        await tester.enterText(find.byType(EditableText), text);
        await tester.pumpAndSettle();
      }

      await enter('home');
      expect(find.text(l.panelBanAddressInvalid), findsOneWidget);
      await enter('198.51.100.4');
      expect(find.text(l.panelBanAddressListed), findsOneWidget);
      await enter('192.0.2.0/24');
      await tapDialogButton(
        tester,
        UiLocalizations.of(tester.element(find.byType(InputDialog))).submit,
      );
      expect(find.text('192.0.2.0/24'), findsOneWidget);

      await tester.tap(find.byGlyph(AppGlyphs.close).first);
      await tester.pumpAndSettle();
      await save(tester);
      expect(sent().ignore, ['192.0.2.0/24']);
    });

    testWidgets('offers to guard the port SSH really uses, and leaves a rule '
        'not yet saved alone', (tester) async {
      panels.hostNetwork = const PanelHostNetwork(
        firewall: PanelFirewall(
          ports: [PanelFirewallPort(from: 2222, to: 2222, lockedBy: 'ssh')],
        ),
      );
      await pumpTab(tester, (l) => l.settings);
      final l = currentAppLocalizations;
      expect(find.text(l.panelBanPortTip('2222', '22')), findsOneWidget);
      await tester.tap(find.widgetWithText(Chip, l.panelSpanDays(1)));
      await tester.pumpAndSettle();

      await tester.tap(find.text(l.panelBanPortFix));
      await tester.pumpAndSettle();
      expect(sent().port, '22,2222');
      expect(sent().banTimeSec, 600);
      expect(find.text(l.panelBanPort), findsNothing);

      await save(tester);
      expect(sent().port, '22,2222');
      expect(sent().banTimeSec, 86400);
    });

    testWidgets('does not claim to guard a port it leaves open', (
      tester,
    ) async {
      panels.fail2ban = panels.fail2ban.copyWith(
        settings: const PanelFail2banSettings(port: '2222', editable: false),
      );
      await pumpTab(tester, (l) => l.overview);
      final l = currentAppLocalizations;
      expect(find.text(l.panelBanPort), findsOneWidget);
      expect(find.text(l.panelBanOff), findsOneWidget);
      expect(find.text(l.panelBanOn), findsNothing);
      expect(find.text(l.panelBanPortFix), findsNothing);
    });

    testWidgets('only shows settings somebody changed by hand', (tester) async {
      panels.fail2ban = panels.fail2ban.copyWith(
        settings: panels.fail2ban.settings.copyWith(editable: false),
      );
      await pumpTab(tester, (l) => l.settings);
      final l = currentAppLocalizations;
      expect(find.text(l.panelBanLockedTip), findsOneWidget);
      expect(find.text(l.panelBanTimes(5)), findsOneWidget);
      expect(find.text('198.51.100.4'), findsOneWidget);
      expect(find.byType(Slider), findsNothing);
      expect(find.text(l.panelBanAddAddress), findsNothing);
    });
  });
}

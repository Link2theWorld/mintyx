import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/views/profiles/panel/network.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_panel.dart';
import 'ops_harness.dart';

void main() {
  late FakePanels panels;

  setUp(() => panels = FakePanels());

  Future<void> pumpNetwork(
    WidgetTester tester, {
    Size size = const Size(760, 800),
  }) => pumpOpsPage(
    tester,
    panels,
    Scaffold(
      title: 'Settings',
      body: ListView(children: const [PanelNetworkSection(serverId: 'tokyo')]),
    ),
    size: size,
  );

  Finder rowOf(String port) => find.ancestor(
    of: find.textContaining(port, findRichText: true),
    matching: find.byType(ListRow),
  );

  Finder closeOf(String port) => find.descendant(
    of: rowOf(port),
    matching: find.byTooltip(currentAppLocalizations.panelPortClose),
  );

  Future<void> settleBanner(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
  }

  testWidgets('says what each port is for and which must stay', (tester) async {
    await pumpNetwork(tester);
    final l = currentAppLocalizations;
    expect(find.text(l.panelPortForSsh), findsOneWidget);
    expect(find.text(l.panelPortForLine('首尔')), findsOneWidget);
    expect(find.text(l.panelPortForStoppedLine('备用')), findsOneWidget);
    expect(closeOf('22  '), findsNothing);
    expect(closeOf('443  TCP'), findsNothing);
    expect(closeOf('8443  '), findsOneWidget);
    expect(closeOf('9000–9010  ${l.panelRuleNetworkBoth}'), findsOneWidget);
  });

  testWidgets('closes a port once it was asked for', (tester) async {
    await pumpNetwork(tester);
    final l = currentAppLocalizations;
    await tester.tap(closeOf('9000–9010'));
    await tester.pumpAndSettle();
    expect(find.text(l.panelPortCloseConfirm('9000–9010')), findsOneWidget);
    await tapDialogButton(tester, l.cancel);
    expect(panels.calls, isNot(contains('closePort /9000')));

    final gate = panels.gates['Tokyo closePort /9000'] = Completer<void>();
    await tester.tap(closeOf('9000–9010'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, l.panelPortClose));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      find.descendant(
        of: rowOf('9000–9010'),
        matching: find.byType(ActivityIndicator),
      ),
      findsOneWidget,
    );
    gate.complete();
    await tester.pumpAndSettle();
    expect(rowOf('9000–9010'), findsNothing);
  });

  testWidgets('keeps a port the server will not close', (tester) async {
    await pumpNetwork(tester);
    final l = currentAppLocalizations;
    panels.callFailures['closePort'] = const PanelException(
      status: 409,
      code: 'conflict',
      field: 'lockedPort',
    );
    await tester.tap(closeOf('8443  '));
    await tester.pumpAndSettle();
    await tapDialogButton(tester, l.panelPortClose);
    expect(find.text(l.panelPortLocked), findsOneWidget);
    expect(closeOf('8443  '), findsOneWidget);
    await settleBanner(tester);
  });

  testWidgets('opens a port, for both kinds unless told', (tester) async {
    await pumpNetwork(tester);
    final l = currentAppLocalizations;
    await tester.tap(find.byTooltip(l.panelPortOpen));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '70000');
    await tester.tap(find.text(l.add));
    await tester.pumpAndSettle();
    expect(find.text(l.panelLinePortInvalid), findsOneWidget);
    expect(panels.calls, isNot(contains('openPort')));

    await tester.enterText(find.byType(TextField), '25565');
    await tester.pump();
    expect(find.text(l.panelLinePortInvalid), findsNothing);
    await tester.tap(find.text(l.add));
    await tester.pumpAndSettle();
    expect(panels.calls, contains('openPort'));
    expect(
      panels.hostNetwork.firewall.ports.last,
      const PanelFirewallPort(from: 25565, to: 25565),
    );
    expect(find.byType(TextField), findsNothing);
    expect(rowOf('25565  '), findsOneWidget);
  });

  testWidgets('keeps the form up when the port could not be opened', (
    tester,
  ) async {
    await pumpNetwork(tester);
    final l = currentAppLocalizations;
    await tester.tap(find.byTooltip(l.panelPortOpen));
    await tester.pumpAndSettle();
    panels.callFailures['openPort'] = const PanelException(
      status: 403,
      code: 'forbidden',
      message: 'this token is read-only',
    );
    await tester.enterText(find.byType(TextField), '25565');
    await tester.tap(find.text(l.add));
    await tester.pumpAndSettle();
    expect(find.text(l.panelReadOnly), findsOneWidget);
    expect(find.text('25565'), findsOneWidget);
  });

  testWidgets('says every port is open when nothing guards them', (
    tester,
  ) async {
    panels.hostNetwork = panels.hostNetwork.copyWith(
      firewall: const PanelFirewall(),
    );
    await pumpNetwork(tester);
    final l = currentAppLocalizations;
    expect(find.text(l.panelPortsAllOpen), findsOneWidget);
    expect(find.byTooltip(l.panelPortOpen), findsNothing);
  });

  testWidgets('says so when the firewall lets nothing in', (tester) async {
    panels.hostNetwork = panels.hostNetwork.copyWith(
      firewall: const PanelFirewall(backend: 'ufw'),
    );
    await pumpNetwork(tester);
    final l = currentAppLocalizations;
    expect(find.text(l.panelPortsNone), findsOneWidget);
    expect(find.byTooltip(l.panelPortOpen), findsOneWidget);
  });

  Switch boost(WidgetTester tester) =>
      tester.widget<Switch>(find.byType(Switch));

  testWidgets('moves the boost at once and back when refused', (tester) async {
    await pumpNetwork(tester);
    final l = currentAppLocalizations;
    final gate = panels.gates['Tokyo setNetworkBoost'] = Completer<void>();
    final before = boost(tester).value;
    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(boost(tester).value, !before);
    gate.complete();
    await tester.pumpAndSettle();
    expect(boost(tester).value, !before);
    expect(panels.hostNetwork.boost.on, !before);

    panels.callFailures['setNetworkBoost'] = const PanelException(
      status: 409,
      code: 'conflict',
      field: 'boost',
    );
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(find.text(l.panelBoostElsewhere), findsOneWidget);
    expect(boost(tester).value, !before);
    await settleBanner(tester);
  });

  testWidgets('cannot turn on a boost the system lacks', (tester) async {
    panels.hostNetwork = panels.hostNetwork.copyWith(
      boost: const PanelNetworkBoost(),
    );
    await pumpNetwork(tester);
    expect(boost(tester).onChanged, isNull);
    expect(
      find.text(currentAppLocalizations.panelBoostUnsupported),
      findsOneWidget,
    );
  });

  testWidgets('says what went wrong while loading', (tester) async {
    panels.failures['Tokyo hostNetwork'] = const PanelException.outdated();
    await pumpNetwork(tester);
    final l = currentAppLocalizations;
    expect(find.text(l.panelPortsOpen), findsOneWidget);
    expect(
      find.text(panelErrorMessage(panels.failures.values.single)),
      findsOneWidget,
    );
    expect(find.byType(Switch), findsNothing);
  });

  testWidgets('fits a phone', (tester) async {
    await pumpNetwork(tester, size: const Size(375, 812));
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip(currentAppLocalizations.panelPortOpen));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

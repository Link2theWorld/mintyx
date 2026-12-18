import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/logs.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_panel.dart';
import '../../helpers/glyph_finders.dart';
import 'ops_harness.dart';

const _lines = [
  '2026/12/07 08:00:01 [Info] Xray 25.10.15 started',
  '2026/12/07 08:00:02 [Warning] core: Xray 25.10.15 started',
  '2026/12/07 08:01:44 [Info] [1234] proxy/vless/inbound: firstLen = 1',
];

void main() {
  late FakePanels panels;

  setUp(() => panels = FakePanels()..engineLogs = _lines);

  Future<void> pumpLogs(WidgetTester tester) =>
      pumpOpsPage(tester, panels, const PanelEngineLogsView(serverId: 'tokyo'));

  testWidgets('the lines show newest at the bottom and copy as one text', (
    tester,
  ) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await pumpLogs(tester);

    for (final line in _lines) {
      expect(find.text(line), findsOneWidget);
    }
    expect(
      tester.getTopLeft(find.text(_lines.first)).dy,
      lessThan(tester.getTopLeft(find.text(_lines.last)).dy),
    );

    await tester.tap(find.byGlyph(AppGlyphs.copy));
    await tester.pumpAndSettle();

    expect(copied, _lines.join('\n'));
  });

  testWidgets('a refresh reads the log again', (tester) async {
    await pumpLogs(tester);
    panels.engineLogs = [..._lines, 'one more line'];

    await tester.tap(find.byGlyph(AppGlyphs.refresh));
    await tester.pumpAndSettle();

    expect(panels.calls.where((call) => call == 'engineLogs'), hasLength(2));
    expect(find.text('one more line'), findsOneWidget);
  });

  testWidgets('the log reads itself again every 5 s at the newest line', (
    tester,
  ) async {
    await pumpLogs(tester);
    Iterable<String> reads() =>
        panels.calls.where((call) => call == 'engineLogs');
    panels.engineLogs = [..._lines, 'one more line'];

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    expect(reads(), hasLength(2));
    expect(find.text('one more line'), findsOneWidget);

    panels.engineLogs = [
      for (var index = 0; index < 120; index++) 'line $index',
    ];
    await tester.tap(find.byGlyph(AppGlyphs.refresh));
    await tester.pumpAndSettle();
    expect(reads(), hasLength(3));
    await tester.drag(find.text('line 119'), const Offset(0, 300));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    expect(reads(), hasLength(3));
  });

  testWidgets('an empty log says so', (tester) async {
    panels.engineLogs = const [];
    await pumpLogs(tester);

    expect(find.text(currentAppLocalizations.panelLogEmpty), findsOneWidget);
  });

  testWidgets('a failed read says why', (tester) async {
    panels.failures[opsServer.name] = const PanelException(
      status: 401,
      code: 'unauthorized',
    );
    await pumpLogs(tester);
    final l = currentAppLocalizations;

    expect(find.text(l.panelLoadFailed), findsOneWidget);
    expect(find.text(l.panelUnauthorized), findsOneWidget);
  });
}

import 'dart:ui' show PointerDeviceKind;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/software/charts.dart';
import 'package:fl_clash/views/profiles/panel/software/widgets.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_panel.dart';
import 'ops_harness.dart';

void main() {
  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    Size size = const Size(600, 600),
  }) => pumpOpsPage(
    tester,
    FakePanels(),
    Align(alignment: Alignment.topLeft, child: child),
    size: size,
  );

  group('PanelBarChart', () {
    const bars = [
      PanelBar(label: '1', title: 'Dec 1', values: [30, 10]),
      PanelBar(label: '2', title: 'Dec 2', values: [70, 20]),
      PanelBar(label: '3', title: 'Dec 3', values: [0, 0]),
    ];

    Future<TestGesture> hover(WidgetTester tester, double x) async {
      final chart = tester.getRect(find.byType(PanelBarChart));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(Offset(chart.left + x, chart.bottom - 60));
      await tester.pump();
      return mouse;
    }

    testWidgets('pointing at a bar reads out each series, leaving clears it', (
      tester,
    ) async {
      await pump(
        tester,
        PanelBarChart(
          bars: bars,
          series: const ['Down', 'Up'],
          format: (value) => '${value.round()} GB',
        ),
      );
      expect(find.text('Down'), findsOneWidget);
      expect(find.text('Dec 1'), findsNothing);

      final mouse = await hover(tester, 40);
      expect(find.text('Dec 1'), findsOneWidget);
      expect(find.text('30 GB'), findsOneWidget);
      expect(find.text('10 GB'), findsOneWidget);

      await mouse.moveTo(const Offset(590, 590));
      await tester.pump();
      expect(find.text('Dec 1'), findsNothing);
    });

    testWidgets('one series has no legend and a touch picks a bar', (
      tester,
    ) async {
      await pump(
        tester,
        PanelBarChart(
          bars: const [
            PanelBar(label: 'Mon', values: [3]),
            PanelBar(label: 'Tue', values: [5]),
          ],
          series: const ['Bans'],
          format: (value) => '$value',
        ),
      );
      expect(find.text('Bans'), findsNothing);
      final chart = tester.getRect(find.byType(PanelBarChart));
      await tester.tapAt(Offset(chart.right - 60, chart.center.dy));
      await tester.pump();
      expect(find.text('Tue'), findsOneWidget);
      expect(find.text('5'), findsOneWidget);
    });

    testWidgets('the callout of the last bar stays inside, and every bar is '
        'read to a screen reader', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(
        tester,
        SizedBox(
          width: 300,
          child: PanelBarChart(
            bars: bars,
            series: const ['Down', 'Up'],
            format: (value) => '${value.round()} GB',
          ),
        ),
      );
      await hover(tester, 220);
      expect(
        tester.getRect(find.text('Dec 3')).right,
        lessThanOrEqualTo(tester.getRect(find.byType(PanelBarChart)).right),
      );
      expect(
        find.bySemanticsLabel('Dec 2, Down 70 GB, Up 20 GB'),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('nothing at all, and nothing yet, still draw', (tester) async {
      for (final bars in const [
        <PanelBar>[],
        [
          PanelBar(label: 'Mon', values: [0]),
        ],
      ]) {
        await pump(
          tester,
          PanelBarChart(bars: bars, format: (value) => '$value'),
        );
        expect(tester.takeException(), isNull);
      }
    });
  });

  testWidgets('a donut names each part beside its ring, under it when narrow', (
    tester,
  ) async {
    const donut = PanelDonut(
      shares: [
        (label: 'Images', value: 60, text: '6 GB'),
        (label: 'Volumes', value: 40, text: '4 GB'),
      ],
      total: '10 GB',
    );
    await pump(tester, donut);
    expect(find.text('10 GB'), findsOneWidget);
    expect(find.text('6 GB'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Images')).dx,
      greaterThan(tester.getTopRight(find.text('10 GB')).dx),
    );

    await pump(tester, const SizedBox(width: 280, child: donut));
    expect(
      tester.getTopLeft(find.text('Images')).dy,
      greaterThan(tester.getBottomLeft(find.text('10 GB')).dy),
    );
  });

  testWidgets('a ring takes any share and shows its reading', (tester) async {
    for (final share in [-1.0, 0.0, 0.42, 3.0]) {
      await pump(
        tester,
        PanelRing(share: share, value: '42%', label: 'Processor'),
      );
      expect(find.text('42%'), findsOneWidget);
      expect(find.text('Processor'), findsOneWidget);
    }
    expect(PanelTone.ofLoad(0.4), PanelTone.neutral);
    expect(PanelTone.ofLoad(0.8), PanelTone.warn);
    expect(PanelTone.ofLoad(0.95), PanelTone.bad);
  });

  testWidgets('a log asks again every five seconds, but not under a reader '
      'who scrolled back', (tester) async {
    var asked = 0;
    await pump(
      tester,
      PanelLogPane(
        value: AsyncData([for (var i = 0; i < 200; i++) 'line $i']),
        onRefresh: () async => asked++,
      ),
    );
    final l = currentAppLocalizations;
    expect(find.text('line 199'), findsOneWidget);
    expect(find.text(l.panelLogRecent(200)), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    expect(asked, 1);
    await tester.drag(find.byType(PrismListView), const Offset(0, 300));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    expect(asked, 1);
    await tester.tap(find.byTooltip(l.refresh));
    await tester.pump();
    expect(asked, 2);
  });

  testWidgets('an empty log says so', (tester) async {
    await pump(
      tester,
      PanelLogPane(value: const AsyncData([]), onRefresh: () async {}),
    );
    expect(find.text(currentAppLocalizations.panelLogEmpty), findsOneWidget);
  });

  testWidgets('cards share rows, two across on a phone', (tester) async {
    final grid = PanelCardGrid(
      children: [
        for (var index = 0; index < 4; index++)
          PanelStatCard(
            glyph: AppGlyphs.cpu,
            title: 'card $index',
            value: '$index',
            share: index == 0 ? (used: 1, total: 4) : null,
          ),
      ],
    );
    await pump(tester, grid, size: const Size(900, 600));
    double top(int index) => tester.getTopLeft(find.text('card $index')).dy;
    expect(top(3), top(0));

    await pump(tester, grid, size: const Size(400, 600));
    expect(top(1), top(0));
    expect(top(2), greaterThan(top(0)));
  });

  testWidgets('a meter, an empty state and a notice read what they are given', (
    tester,
  ) async {
    var pressed = 0;
    await pump(
      tester,
      Column(
        children: [
          const PanelMeter(
            label: 'nginx',
            value: '12%',
            share: 0.12,
            detail: '80 MB',
          ),
          PanelEmptyState(
            title: 'No sites yet',
            message: 'Add one',
            action: TextButton(
              onPressed: () => pressed++,
              child: const Text('Add'),
            ),
          ),
          PanelNotice(title: 'Careful', onDismiss: () => pressed++),
        ],
      ),
    );
    for (final text in ['nginx', '12%', '80 MB', 'No sites yet', 'Careful']) {
      expect(find.text(text), findsOneWidget);
    }
    await tester.tap(find.text('Add'));
    await tester.tap(find.byTooltip(currentAppLocalizations.close));
    expect(pressed, 2);
  });
}

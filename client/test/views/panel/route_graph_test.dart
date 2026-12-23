import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/views/profiles/panel/desktop_tabs.dart';
import 'package:fl_clash/views/profiles/panel/exits_form.dart';
import 'package:fl_clash/views/profiles/panel/route_graph.dart';
import 'package:fl_clash/views/profiles/panel/route_graph/board.dart';
import 'package:fl_clash/views/profiles/panel/route_graph/model.dart';
import 'package:fl_clash/views/profiles/panel/route_graph/nodes.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_panel.dart';
import 'ops_harness.dart';

const _phone = Size(375, 812);
const _page = PanelRouteGraphView(serverId: 'tokyo');

/// Main leaves through Osaka and then Relay; Video goes straight out.
FakePanels _panels() => FakePanels()
  ..lines = const [
    PanelLine(id: 1, name: 'Main', protocol: 'vless', port: 443, exitId: 1),
    PanelLine(id: 2, name: 'Video', protocol: 'hysteria2', port: 8443),
  ]
  ..exits = const [
    PanelExit(
      id: 1,
      name: 'Osaka',
      region: 'jp',
      nextId: 2,
      summary: PanelExitSummary(
        protocol: 'vless',
        host: '198.51.100.8',
        port: 443,
      ),
    ),
    PanelExit(id: 2, name: 'Relay'),
    PanelExit(id: 3, name: 'Seattle'),
  ]
  ..latencies = const PanelExitLatencies(
    exits: [PanelExitLatency(id: 1, rttMs: 41.6)],
  );

Finder _node(String title) =>
    find.ancestor(of: find.text(title), matching: find.byType(RouteNodeTile));

Offset _port(WidgetTester tester, String title) =>
    tester.getRect(_node(title)).centerRight;

/// Draws a wire from the dot of [from] and lets go of it at [to].
Future<void> _draw(WidgetTester tester, String from, Offset to) async {
  final start = _port(tester, from);
  final gesture = await tester.startGesture(start);
  await gesture.moveTo(Offset.lerp(start, to, 0.5)!);
  await tester.pump();
  await gesture.moveTo(to);
  await tester.pump();
  await gesture.up();
  await tester.pumpAndSettle();
}

/// A press half way along the wire between two nodes.
Future<void> _tapWire(WidgetTester tester, String from, String to) async {
  final start = _port(tester, from);
  final end = tester.getRect(_node(to)).centerLeft;
  await tester.tapAt(Offset.lerp(start, end, 0.5)!);
  await tester.pumpAndSettle();
}

void main() {
  final l = currentAppLocalizations;

  testWidgets('a wire drawn to an exit waits to be applied, then goes out '
      'alone', (tester) async {
    final panels = _panels();
    await pumpOpsPage(tester, panels, _page);
    expect(find.text('42 ms'), findsOneWidget);
    expect(find.text(l.panelExitRoutingPending), findsNothing);

    await _draw(tester, 'Video', tester.getCenter(_node('Seattle')));

    expect(
      find.descendant(
        of: _node('Video'),
        matching: find.text(l.panelExitRoutingPending),
      ),
      findsOneWidget,
    );
    expect(panels.calls, isNot(contains('updateRouting')));

    await tester.tap(find.text(l.panelExitRoutingApply(1)));
    await tester.pumpAndSettle();

    expect(panels.bodies['updateRouting'], {
      'lines': [
        {'id': 2, 'exitId': 3},
      ],
      'exits': <Object?>[],
    });
    expect(find.text(l.panelExitRoutingApplied), findsOneWidget);
    expect(find.text(l.panelExitRoutingPending), findsNothing);
  });

  testWidgets('a wire let go of over nothing changes nothing', (tester) async {
    await pumpOpsPage(tester, _panels(), _page);

    await _draw(tester, 'Video', const Offset(450, 740));

    expect(find.text(l.panelExitRoutingPending), findsNothing);
  });

  testWidgets('while a wire is drawn, what cannot take it is greyed out and '
      'refuses it', (tester) async {
    await pumpOpsPage(tester, _panels(), _page);
    final board = tester.widget<RouteFlow>(find.byType(RouteFlow)).board;
    final start = _port(tester, 'Relay');

    final gesture = await tester.startGesture(start);
    await gesture.moveTo(tester.getCenter(_node('Osaka')));
    await tester.pump();
    double opacity(String title) => board.opacityOf(
      board.nodeAt(board.toScene(tester.getCenter(_node(title))))!,
    );
    expect(opacity('Osaka'), lessThan(1));
    expect(opacity('Main'), lessThan(1));
    expect(opacity('Seattle'), 1);
    expect(opacity('Internet'), 1);
    await gesture.up();
    await tester.pumpAndSettle();

    expect(
      find.text(l.panelExitRoutingLoop('Relay → Osaka → Relay')),
      findsOneWidget,
    );
    expect(find.text(l.panelExitRoutingPending), findsNothing);
    expect(opacity('Osaka'), 1);
  });

  testWidgets('an exit hands on to another, and undo takes back one step at '
      'a time', (tester) async {
    await pumpOpsPage(tester, _panels(), _page);

    await _draw(tester, 'Relay', tester.getCenter(_node('Seattle')));
    await _draw(tester, 'Video', tester.getCenter(_node('Osaka')));
    expect(find.text(l.panelExitRoutingApply(2)), findsOneWidget);

    await tester.tap(find.text(l.undo));
    await tester.pumpAndSettle();
    expect(find.text(l.panelExitRoutingApply(1)), findsOneWidget);

    final control = system.isMacOS
        ? LogicalKeyboardKey.metaLeft
        : LogicalKeyboardKey.controlLeft;
    await tester.sendKeyDownEvent(control);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(control);
    await tester.pumpAndSettle();
    expect(find.text(l.panelExitRoutingPending), findsNothing);
  });

  testWidgets('a tapped wire offers to be cut', (tester) async {
    final panels = _panels();
    await pumpOpsPage(tester, panels, _page);

    await _tapWire(tester, 'Main', 'Osaka');
    await tester.tap(find.byTooltip(l.disconnect));
    await tester.pumpAndSettle();
    expect(find.byTooltip(l.disconnect), findsNothing);

    await tester.tap(find.text(l.panelExitRoutingApply(1)));
    await tester.pumpAndSettle();
    expect(panels.bodies['updateRouting'], {
      'lines': [
        {'id': 1, 'exitId': null},
      ],
      'exits': <Object?>[],
    });
  });

  testWidgets('a wire under the mouse is cut with the delete key', (
    tester,
  ) async {
    await pumpOpsPage(tester, _panels(), _page);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);

    await mouse.moveTo(
      Offset.lerp(
        _port(tester, 'Main'),
        tester.getRect(_node('Osaka')).centerLeft,
        0.5,
      )!,
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip(l.disconnect), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pumpAndSettle();

    expect(find.text(l.panelExitRoutingApply(1)), findsOneWidget);
  });

  testWidgets('changes drawn while others are applied are kept', (
    tester,
  ) async {
    final panels = _panels();
    await pumpOpsPage(tester, panels, _page);
    await _draw(tester, 'Video', tester.getCenter(_node('Seattle')));

    final answer = panels.gates['Tokyo updateRouting'] = Completer<void>();
    await tester.tap(find.text(l.panelExitRoutingApply(1)));
    await tester.pump();
    final start = _port(tester, 'Main');
    final gesture = await tester.startGesture(start);
    await gesture.moveTo(tester.getCenter(_node('Seattle')));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    answer.complete();
    await tester.pumpAndSettle();

    expect(find.text(l.panelExitRoutingApply(1)), findsOneWidget);
    expect(
      find.descendant(
        of: _node('Main'),
        matching: find.text(l.panelExitRoutingPending),
      ),
      findsOneWidget,
    );
  });

  testWidgets('wires applied stay drawn while what the panel has cannot be '
      'read, and it is asked again', (tester) async {
    final panels = _panels();
    await pumpOpsPage(tester, panels, _page);
    await _draw(tester, 'Video', tester.getCenter(_node('Seattle')));
    RouteNode videoTo() => tester
        .widget<RouteFlow>(find.byType(RouteFlow))
        .board
        .tracks
        .firstWhere((track) => track.wire.from == lineNode(2))
        .wire
        .to;
    expect(videoTo(), exitNode(3));

    panels.failures['Tokyo routing'] = const PanelException(status: 502);
    await tester.tap(find.text(l.panelExitRoutingApply(1)));
    await tester.pumpAndSettle();
    expect(panels.lines.last.exitId, 3);
    expect(videoTo(), exitNode(3));

    panels.failures.clear();
    await tester.pump(const Duration(seconds: 16));
    await tester.pumpAndSettle();
    expect(videoTo(), exitNode(3));
    expect(find.text(l.panelExitRoutingPending), findsNothing);
  });

  testWidgets('changes the panel refuses stay to be applied again', (
    tester,
  ) async {
    final panels = _panels();
    await pumpOpsPage(tester, panels, _page);
    const refused = PanelException(status: 403, code: 'forbidden');
    panels.changeFailures['updateRouting'] = refused;

    await _draw(tester, 'Video', tester.getCenter(_node('Seattle')));
    await tester.tap(find.text(l.panelExitRoutingApply(1)));
    await tester.pumpAndSettle();

    expect(find.text(panelErrorMessage(refused)), findsOneWidget);
    expect(find.text(l.panelExitRoutingApply(1)), findsOneWidget);
  });

  testWidgets('a moved node is kept where the web panel finds it too', (
    tester,
  ) async {
    final panels = _panels();
    await pumpOpsPage(tester, panels, _page);
    final before = tester.getRect(_node('Seattle'));
    final board = tester.widget<RouteFlow>(find.byType(RouteFlow)).board;
    final was = board.rects.entries.firstWhere((entry) => entry.key.id == 3);

    await tester.dragFrom(before.center, const Offset(30, 60));
    await tester.pumpAndSettle();

    expect(
      tester.getRect(_node('Seattle')).topLeft,
      offsetMoreOrLessEquals(before.topLeft + const Offset(30, 60), epsilon: 1),
    );
    final moved = was.value.topLeft + const Offset(30, 60) / board.scale;
    expect(
      panels.graphLayout.positions['exit-3'],
      PanelGraphPoint(x: moved.dx.roundToDouble(), y: moved.dy.roundToDouble()),
    );
    expect(
      panels.graphLayout.positions.keys,
      containsAll(['visitors', 'server', 'line-1', 'internet']),
    );

    await tester.tap(find.byTooltip(l.panelRouteTidy));
    await tester.pumpAndSettle();
    expect(panels.graphLayout.positions, isEmpty);
    expect(
      tester.getRect(_node('Seattle')).topLeft,
      offsetMoreOrLessEquals(before.topLeft),
    );
  });

  testWidgets('the newest arrangement is saved when one is on its way', (
    tester,
  ) async {
    final panels = _panels();
    await pumpOpsPage(tester, panels, _page);
    final answer = panels.gates['Tokyo saveGraphLayout'] = Completer<void>();

    for (var i = 0; i < 3; i++) {
      await tester.dragFrom(
        tester.getCenter(_node('Seattle')),
        const Offset(0, 30),
      );
      await tester.pump();
    }
    final board = tester.widget<RouteFlow>(find.byType(RouteFlow)).board;
    final at = board.rects.entries.firstWhere((entry) => entry.key.id == 3);
    answer.complete();
    await tester.pumpAndSettle();

    expect(panels.calls.where((call) => call == 'saveGraphLayout').length, 2);
    expect(
      panels.graphLayout.positions['exit-3']!.y,
      at.value.top.roundToDouble(),
    );
  });

  testWidgets('an arrangement that could not be read is waited for, not saved '
      'over', (tester) async {
    const osaka = PanelGraphPoint(x: 777, y: 333);
    final panels = _panels()
      ..graphLayout = const PanelGraphLayout(positions: {'exit-1': osaka})
      ..failures['Tokyo graphLayout'] = const PanelException(status: 502);
    await pumpOpsPage(tester, panels, _page);
    expect(find.byType(RouteFlow), findsNothing);

    panels.failures.clear();
    await tester.pump(const Duration(seconds: 16));
    await tester.pumpAndSettle();
    await tester.dragFrom(
      tester.getCenter(_node('Seattle')),
      const Offset(0, 30),
    );
    await tester.pumpAndSettle();
    expect(panels.graphLayout.positions, hasLength(greaterThan(1)));
    expect(panels.graphLayout.positions['exit-1'], osaka);
  });

  testWidgets('a panel that keeps no arrangement still shows the graph', (
    tester,
  ) async {
    final panels = _panels()
      ..failures['Tokyo graphLayout'] = const PanelException.outdated();
    await pumpOpsPage(tester, panels, _page);

    expect(_node('Seattle'), findsOneWidget);
  });

  testWidgets('a node stands where the web panel put it', (tester) async {
    final panels = _panels()
      ..graphLayout = const PanelGraphLayout(
        positions: {'exit-3': PanelGraphPoint(x: 640, y: 600)},
      );
    await pumpOpsPage(tester, panels, _page);
    final board = tester.widget<RouteFlow>(find.byType(RouteFlow)).board;

    expect(
      board.toScene(tester.getRect(_node('Seattle')).topLeft),
      offsetMoreOrLessEquals(const Offset(640, 600)),
    );
    expect(
      board.toScene(tester.getRect(_node('Osaka')).topLeft),
      offsetMoreOrLessEquals(const Offset(640, 40)),
    );
  });

  testWidgets('the wheel zooms about the pointer and a drag pans', (
    tester,
  ) async {
    await pumpOpsPage(tester, _panels(), _page);
    final before = tester.getRect(_node('Osaka'));

    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: before.topLeft + const Offset(2, 2),
        scrollDelta: const Offset(0, -120),
      ),
    );
    await tester.pumpAndSettle();
    final zoomed = tester.getRect(_node('Osaka'));
    expect(zoomed.width, greaterThan(before.width * 1.2));
    expect((zoomed.topLeft - before.topLeft).distance, lessThan(4));

    final gesture = await tester.startGesture(const Offset(450, 740));
    await gesture.moveBy(const Offset(-40, 0));
    await tester.pump();
    final taken = tester.getRect(_node('Osaka'));
    await gesture.moveBy(const Offset(-60, -40));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(
      tester.getRect(_node('Osaka')).topLeft,
      offsetMoreOrLessEquals(
        taken.topLeft - const Offset(60, 40),
        epsilon: 0.01,
      ),
    );

    await tester.tap(find.byTooltip(l.panelRouteShowAll));
    await tester.pumpAndSettle();
    expect(
      tester.getRect(_node('Osaka')).topLeft,
      offsetMoreOrLessEquals(before.topLeft, epsilon: 0.1),
    );
  });

  testWidgets('a tapped line shows its card, and asks before it goes off', (
    tester,
  ) async {
    final panels = _panels();
    await pumpOpsPage(tester, panels, _page);

    await tester.tap(_node('Main'));
    await tester.pumpAndSettle();
    final card = find.byType(RouteNodeDetails);
    expect(
      find.descendant(of: card, matching: find.text('443')),
      findsOneWidget,
    );

    await tester.tap(find.descendant(of: card, matching: find.byType(Switch)));
    await tester.pumpAndSettle();
    expect(find.text(l.panelRouteLineOffTip('Main')), findsOneWidget);
    expect(panels.calls, isNot(contains('line 1 false')));
    await tapDialogButton(tester, l.turnOff);
    expect(panels.calls, contains('line 1 false'));
    expect(
      find.descendant(of: _node('Main'), matching: find.text(l.disabled)),
      findsOneWidget,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(card, findsNothing);
  });

  testWidgets('a tapped exit shows its address and latency and opens its '
      'editor', (tester) async {
    await pumpOpsPage(tester, _panels(), _page);

    await tester.tap(_node('Osaka'));
    await tester.pumpAndSettle();
    final card = find.byType(RouteNodeDetails);
    expect(
      find.descendant(of: card, matching: find.text('198.51.100.8:443')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.text('42 ms')),
      findsOneWidget,
    );
    await tester.tap(find.descendant(of: card, matching: find.text(l.edit)));
    await tester.pumpAndSettle();

    expect(find.byType(PanelExitForm), findsOneWidget);
  });

  testWidgets('on a phone a line is tapped, then where it goes', (
    tester,
  ) async {
    final panels = _panels();
    await pumpOpsPage(tester, panels, _page, size: _phone);
    expect(find.text(l.panelRouteTapHint), findsOneWidget);
    expect(find.byTooltip(l.panelRouteTidy), findsNothing);

    await tester.tap(_node('Video'));
    await tester.pumpAndSettle();
    expect(find.byType(RouteNodeDetails), findsOneWidget);
    expect(find.text(l.panelRouteTapTargetHint), findsOneWidget);
    await tester.tap(_node('Seattle'));
    await tester.pumpAndSettle();

    expect(find.byType(RouteNodeDetails), findsNothing);
    await tester.tap(find.text(l.panelExitRoutingApply(1)));
    await tester.pumpAndSettle();
    expect(panels.bodies['updateRouting'], {
      'lines': [
        {'id': 2, 'exitId': 3},
      ],
      'exits': <Object?>[],
    });
  });

  testWidgets('on a phone a line going off says nothing of the next one '
      'tapped', (tester) async {
    final panels = _panels();
    await pumpOpsPage(tester, panels, _page, size: _phone);
    await tester.tap(_node('Main'));
    await tester.pumpAndSettle();
    final answer = panels.gates['Tokyo line 1 false'] = Completer<void>();
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, l.turnOff));
    await tester.pump();
    final sending = find.descendant(
      of: find.byType(RouteNodeDetails),
      matching: find.byType(ActivityIndicator),
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(sending, findsOneWidget);

    await tester.tap(_node('Video'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(sending, findsNothing);
    expect(tester.widget<Switch>(find.byType(Switch)).onChanged, isNotNull);
    answer.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('a window too low to spread the graph out shows it in columns', (
    tester,
  ) async {
    await pumpOpsPage(tester, _panels(), _page, size: const Size(760, 360));

    expect(find.text(l.panelRouteTapHint), findsOneWidget);
    expect(find.byTooltip(l.panelRouteTidy), findsNothing);
  });

  testWidgets('on a phone exits chain too, and what would loop is refused', (
    tester,
  ) async {
    await pumpOpsPage(tester, _panels(), _page, size: _phone);

    await tester.tap(_node('Relay'));
    await tester.pumpAndSettle();
    await tester.tap(_node('Osaka'));
    await tester.pumpAndSettle();
    expect(
      find.text(l.panelExitRoutingLoop('Relay → Osaka → Relay')),
      findsOneWidget,
    );
    await tester.tap(_node('Seattle'));
    await tester.pumpAndSettle();

    expect(find.text(l.panelExitRoutingApply(1)), findsOneWidget);
  });

  testWidgets('the row on top counts, measures, adds and opens the pages', (
    tester,
  ) async {
    final panels = _panels()
      ..lines = [
        ..._panels().lines,
        const PanelLine(id: 3, name: 'Spare', enabled: false),
      ]
      ..visitors = const [
        PanelVisitor(id: 1, name: 'Ann'),
        PanelVisitor(id: 2, name: 'Bo'),
      ];
    await pumpOpsPage(tester, panels, _page);
    expect(find.text('2/3'), findsOneWidget);

    await tester.tap(find.text(l.panelExitMeasure));
    await tester.pumpAndSettle();
    expect(panels.calls, contains('measureExitLatencies'));

    await tester.tap(find.text(l.panelLines));
    await tester.pumpAndSettle();
    expect(find.byType(PanelLinesTab), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(_node(l.panelVisitors));
    await tester.pumpAndSettle();
    expect(find.byType(PanelVisitorsTab), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text(l.panelExitAdd));
    await tester.pumpAndSettle();
    expect(find.text(l.panelExitKind), findsOneWidget);
  });

  testWidgets('a panel with nothing yet offers the first line and exit', (
    tester,
  ) async {
    await pumpOpsPage(
      tester,
      FakePanels()
        ..lines = const []
        ..exits = const [],
      _page,
    );

    expect(find.text(l.panelLinesEmpty), findsOneWidget);
    expect(find.text(l.panelAddLine), findsOneWidget);
    expect(find.text(l.panelExitAdd), findsOneWidget);
    expect(find.byType(RouteFlow), findsNothing);
  });

  testWidgets('without exits their place is where to add one', (tester) async {
    final panels = _panels()
      ..exits = const []
      ..lines = [
        for (final line in _panels().lines) line.copyWith(exitId: null),
      ];
    await pumpOpsPage(tester, panels, _page);

    await tester.tap(find.byType(RouteGhostTile));
    await tester.pumpAndSettle();

    expect(find.text(l.panelExitKind), findsOneWidget);
  });

  testWidgets('leaving with wires not applied asks first', (tester) async {
    final panels = _panels();
    await pumpOpsPage(
      tester,
      panels,
      Builder(
        builder: (context) => Center(
          child: FilledButton(
            onPressed: () => BaseNavigator.push<void>(context, _page),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await _draw(tester, 'Video', tester.getCenter(_node('Seattle')));

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text(l.panelExitRoutingLeaveTip), findsOneWidget);
    await tapDialogButton(tester, l.panelExitRoutingDiscard);

    expect(find.byType(PanelRouteGraphView), findsNothing);
    expect(panels.calls, isNot(contains('updateRouting')));
  });

  testWidgets('wires on their way out are not offered to be dropped', (
    tester,
  ) async {
    final panels = _panels();
    await pumpOpsPage(
      tester,
      panels,
      Builder(
        builder: (context) => Center(
          child: FilledButton(
            onPressed: () => BaseNavigator.push<void>(context, _page),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await _draw(tester, 'Video', tester.getCenter(_node('Seattle')));
    final answer = panels.gates['Tokyo updateRouting'] = Completer<void>();
    await tester.tap(find.text(l.panelExitRoutingApply(1)));
    await tester.pump();

    await tester.pageBack();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text(l.panelExitRoutingLeaveTip), findsNothing);
    expect(find.byType(PanelRouteGraphView), findsOneWidget);

    answer.complete();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(PanelRouteGraphView), findsNothing);
  });

  testWidgets('a refused arrangement is reported once', (tester) async {
    final panels = _panels();
    await pumpOpsPage(tester, panels, _page);
    const refused = PanelException(status: 403, code: 'forbidden');

    panels.changeFailures['saveGraphLayout'] = refused;
    await tester.dragFrom(
      tester.getCenter(_node('Seattle')),
      const Offset(0, 40),
    );
    await tester.pumpAndSettle();
    expect(find.text(panelErrorMessage(refused)), findsOneWidget);
    expect(panels.graphLayout.positions, isEmpty);
  });

  testWidgets('beads run only while motion is welcome', (tester) async {
    await pumpOpsPage(tester, _panels(), _page);
    int paints() {
      final layer = tester.renderObject<RenderRepaintBoundary>(
        find
            .ancestor(
              of: find.byType(RouteFlow),
              matching: find.byType(RepaintBoundary),
            )
            .first,
      );
      return layer.debugAsymmetricPaintCount;
    }

    final before = paints();
    await tester.pump(const Duration(milliseconds: 40));
    await tester.pump(const Duration(milliseconds: 40));
    expect(paints(), greaterThan(before));

    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpAndSettle();
    final still = paints();
    await tester.pump(const Duration(milliseconds: 40));
    await tester.pump(const Duration(milliseconds: 40));
    expect(paints(), still);
  });
}

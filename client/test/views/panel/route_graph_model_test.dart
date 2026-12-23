import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/views/profiles/panel/route_graph/board.dart';
import 'package:fl_clash/views/profiles/panel/route_graph/model.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _lines = [
  PanelLine(id: 1, name: 'Main'),
  PanelLine(id: 2, name: 'Video'),
  PanelLine(id: 3, name: 'Spare', enabled: false),
];
const _exits = [
  PanelExit(id: 1, name: 'A'),
  PanelExit(id: 2, name: 'B'),
  PanelExit(id: 3, name: 'C'),
  PanelExit(id: 4, name: 'D'),
  PanelExit(id: 5, name: 'E'),
];

/// Line 1 leaves through exit 1 and then 2; the others go straight out.
const _routing = PanelRouting(
  lines: [
    PanelLineRoute(id: 1, exitId: 1),
    PanelLineRoute(id: 2),
    PanelLineRoute(id: 3),
  ],
  exits: [
    PanelExitRoute(id: 1, nextId: 2),
    PanelExitRoute(id: 2),
    PanelExitRoute(id: 3),
    PanelExitRoute(id: 4),
    PanelExitRoute(id: 5),
  ],
);

RouteEdits _connect(RouteEdits edits, RouteNode from, int? to) =>
    edits.connect(edits.over(_routing), from, to);

List<String> _hops(RouteEdits edits, {Set<int> failed = const {}}) => [
  for (final wire in routeWires(
    lines: _lines,
    exits: _exits,
    draft: edits.over(_routing),
    failed: failed,
  ))
    [
      '${wire.from.layoutKey} ${wire.to.layoutKey}',
      if (wire.live) 'live',
      if (wire.pending) 'pending',
      if (wire.broken) 'broken',
    ].join(' '),
];

Map<RouteNode, Offset> _place(
  Map<String, PanelGraphPoint> positions, {
  List<PanelExit> exits = _exits,
}) => placeRouteNodes(
  PanelGraphLayout(positions: positions),
  _lines,
  exits,
  const RouteEdits().over(_routing),
);

void main() {
  test('every hop is a wire, and an exit nobody uses has none', () {
    expect(_hops(const RouteEdits()), [
      'visitors line-1 live',
      'visitors line-2 live',
      'visitors line-3',
      'line-1 exit-1 live',
      'line-2 internet live',
      'line-3 internet',
      'exit-1 exit-2 live',
      'exit-2 internet live',
    ]);
  });

  test('nothing flows past an exit the server cannot reach', () {
    expect(
      _hops(const RouteEdits(), failed: {1}),
      containsAll([
        'line-1 exit-1 live broken',
        'exit-1 exit-2',
        'exit-2 internet',
      ]),
    );
  });

  test('a new wire is pending until it says what the panel already has', () {
    var edits = _connect(const RouteEdits(), lineNode(2), 3);
    expect(edits.length, 1);
    expect(
      _hops(edits),
      containsAll(['line-2 exit-3 live pending', 'exit-3 internet live']),
    );
    edits = _connect(edits, lineNode(2), 4);
    expect(edits.lines, {2: (from: null, to: 4)});
    edits = _connect(edits, lineNode(2), null);
    expect(edits.length, 0);
  });

  test('cutting a wire sends the traffic straight out', () {
    final edits = _connect(const RouteEdits(), lineNode(1), null);
    expect(edits.lines, {1: (from: 1, to: null)});
    expect(_hops(edits), contains('line-1 internet live pending'));
    expect(edits.over(_routing).changes.lines, const [PanelLineRoute(id: 1)]);
  });

  test('exits chain up to four hops and never round in a loop', () {
    var edits = const RouteEdits();
    final loop = routeProblem(edits.over(_routing), exitNode(2), 1);
    expect(loop?.loop, isTrue);
    expect(loop?.ids, [2, 1, 2]);

    edits = _connect(edits, exitNode(2), 3);
    expect(routeProblem(edits.over(_routing), exitNode(3), 4), isNull);
    edits = _connect(edits, exitNode(3), 4);
    expect(edits.over(_routing).chainFrom(1), [1, 2, 3, 4]);
    expect(routeProblem(edits.over(_routing), exitNode(4), 5)?.loop, isFalse);
    expect(routeProblem(edits.over(_routing), exitNode(4), null), isNull);
    expect(routeProblem(edits.over(_routing), lineNode(2), 1), isNull);
  });

  test('changes made while others are applied stay, over what was applied', () {
    const sent = RouteEdits(
      lines: {1: (from: 1, to: null), 2: (from: null, to: 3)},
      exits: {4: (from: null, to: 5)},
    );
    const now = RouteEdits(
      lines: {
        1: (from: 1, to: 2),
        2: (from: null, to: 3),
        3: (from: null, to: 1),
      },
    );
    final left = now.acknowledge(sent);
    expect(left.lines, {3: (from: null, to: 1), 1: (from: null, to: 2)});
    expect(left.exits, {4: (from: 5, to: null)});
  });

  test('a change the panel overtook is gone for good', () {
    const edits = RouteEdits(
      lines: {1: (from: 9, to: 3), 2: (from: null, to: 3)},
    );
    expect(edits.settle(edits.over(_routing)).lines.keys, [2]);
  });

  test('the way through a node is lit from the visitors to the internet', () {
    final wires = routeWires(
      lines: _lines,
      exits: _exits,
      draft: const RouteEdits().over(_routing),
    );
    expect(
      [
        for (final wire in wires)
          if (routeWiresThrough(exitNode(1), wires).contains(wire))
            '${wire.from.layoutKey} ${wire.to.layoutKey}',
      ],
      ['visitors line-1', 'line-1 exit-1', 'exit-1 exit-2', 'exit-2 internet'],
    );
  });

  test('laid out afresh, nodes stand in columns and never overlap', () {
    final rects = routeRects(_place(const {}));
    expect(rects[lineNode(1)]!.left, rects[lineNode(3)]!.left);
    expect(rects[visitorsNode]!.right, lessThan(rects[serverNode]!.left));
    expect(rects[serverNode]!.right, lessThan(rects[exitNode(1)]!.left));
    expect(rects[exitNode(1)]!.right, lessThan(rects[exitNode(2)]!.left));
    expect(rects[exitNode(2)]!.right, lessThan(rects[internetNode]!.left));
    expect(rects[visitorsNode]!.center.dy, 0);
    expect(rects[internetNode]!.center.dy, 0);
    for (final line in _lines) {
      expect(
        rects[serverNode]!.expandToInclude(rects[lineNode(line.id)]!),
        rects[serverNode],
      );
    }
    final cards = [
      for (final MapEntry(key: node, value: rect) in rects.entries)
        if (node != serverNode) rect,
    ];
    for (final (index, card) in cards.indexed) {
      expect(cards.skip(index + 1).where(card.overlaps), isEmpty);
    }
  });

  test(
    'a layout goes out by the web panel\'s names, lines within the frame',
    () {
      final spots = _place(const {});
      final layout = routeLayoutOf(spots);
      expect(layout.positions.keys, {
        'visitors',
        'server',
        'internet',
        for (final line in _lines) 'line-${line.id}',
        for (final exit in _exits) 'exit-${exit.id}',
      });
      expect(layout.positions['line-1'], const PanelGraphPoint(x: 20, y: 46));
      expect(_place(layout.positions), {
        for (final MapEntry(key: node, value: spot) in spots.entries)
          node: Offset(spot.dx.roundToDouble(), spot.dy.roundToDouble()),
      });
    },
  );

  test('what the web panel moved stands there, the rest where it has it', () {
    final spots = _place(const {
      'exit-3': PanelGraphPoint(x: 700, y: 400),
      'line-2': PanelGraphPoint(x: 40, y: 200),
      'exit-99': PanelGraphPoint(x: 1, y: 1),
    });
    expect(spots[exitNode(3)], const Offset(700, 400));
    expect(spots[lineNode(2)], const Offset(40, 200));
    expect(spots[visitorsNode], const Offset(40, 170));
    expect(spots[serverNode], const Offset(320, 0));
    expect(spots[lineNode(1)], const Offset(20, 60));
    expect(spots[exitNode(1)], const Offset(640, 40));
    expect(spots[exitNode(2)], const Offset(940, 40));
    expect(spots[internetNode], const Offset(1240, 180));
    expect(spots.keys, isNot(contains(exitNode(99))));
    final rects = routeRects(spots);
    expect(rects[lineNode(2)]!.topLeft, const Offset(360, 200));
  });

  test('an exit added to a layout saved here keeps clear of the others', () {
    final saved = routeLayoutOf(_place(const {}, exits: _exits.sublist(0, 4)));
    final moved = {
      for (final MapEntry(key: id, value: point) in saved.positions.entries)
        id: id.startsWith('line-')
            ? point
            : PanelGraphPoint(x: point.x + 1000, y: point.y + 50),
    };
    final rects = routeRects(_place(moved));
    final added = rects[exitNode(5)]!;
    expect(added.left, rects[exitNode(1)]!.left);
    for (final exit in _exits.take(4)) {
      expect(rects[exitNode(exit.id)]!.overlaps(added), isFalse);
    }
  });

  test('a line stays within the frame the web panel draws', () {
    expect(clampLineSpot(const Offset(-50, -50), 3), const Offset(0, 38));
    expect(clampLineSpot(const Offset(500, 5000), 3), const Offset(84, 350));
  });

  test('without lines or exits one place is held for the first', () {
    final draft = const RouteEdits().over(const PanelRouting());
    final spots = placeRouteNodes(
      const PanelGraphLayout(),
      const [],
      const [],
      draft,
    );
    expect(spots.keys, contains(lineNode(routeGhostId)));
    expect(spots.keys, contains(exitNode(routeGhostId)));
    expect(routeLayoutOf(spots).positions.keys, [
      'visitors',
      'server',
      'internet',
    ]);
  });

  test('in columns the exits end above the internet, clear of the edge', () {
    final (:rects, :height) = narrowRouteRects(
      343,
      _lines,
      _exits,
      const RouteEdits().over(_routing),
    );
    expect(rects.keys, isNot(contains(serverNode)));
    for (final rect in rects.values) {
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(343 - narrowRouteLane));
      expect(rect.bottom, lessThanOrEqualTo(height));
    }
    expect(rects[internetNode]!.bottom, height);
  });

  test('a wire goes round the exits between its ends', () {
    final rects = {
      lineNode(1): const Rect.fromLTWH(0, 0, 100, 60),
      exitNode(1): const Rect.fromLTWH(200, 0, 100, 60),
      internetNode: const Rect.fromLTWH(400, 0, 100, 60),
    };
    final [track] = routeTracks(rects, [
      (
        from: lineNode(1),
        to: internetNode,
        live: true,
        pending: false,
        broken: false,
      ),
    ]);
    expect(track.at(0), const Offset(100, 30));
    expect(track.at(track.length).dx, closeTo(400, 0.01));
    for (var at = 0.0; at < track.length; at += 4) {
      expect(rects[exitNode(1)]!.contains(track.at(at)), isFalse);
    }
  });
}

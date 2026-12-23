import 'dart:math' as math;

import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/views/profiles/panel/exits_routing.dart';
import 'package:flutter/widgets.dart';

enum RouteNodeKind { visitors, server, line, exit, internet }

typedef RouteNode = ({RouteNodeKind kind, int id});

const RouteNode visitorsNode = (kind: RouteNodeKind.visitors, id: 0);
const RouteNode serverNode = (kind: RouteNodeKind.server, id: 0);
const RouteNode internetNode = (kind: RouteNodeKind.internet, id: 0);

/// Holds the place of the first line or exit while the panel has none.
const routeGhostId = 0;

RouteNode lineNode(int id) => (kind: RouteNodeKind.line, id: id);

RouteNode exitNode(int id) => (kind: RouteNodeKind.exit, id: id);

extension RouteNodeExt on RouteNode {
  bool get isGhost => sends && id == routeGhostId;

  bool get sends => kind == RouteNodeKind.line || kind == RouteNodeKind.exit;

  bool get receives =>
      kind == RouteNodeKind.internet ||
      (kind == RouteNodeKind.exit && !isGhost);

  /// Names the node in the layout, which the web panel reads and writes too.
  String get layoutKey => sends ? '${kind.name}-$id' : kind.name;

  int? get exitId => kind == RouteNodeKind.exit ? id : null;
}

/// What the user drew but has not applied, each change with what it replaced.
@immutable
class RouteEdits {
  const RouteEdits({this.lines = const {}, this.exits = const {}});

  final Map<int, PanelRouteEdit> lines;
  final Map<int, PanelRouteEdit> exits;

  int get length => lines.length + exits.length;

  PanelRoutingDraft over(PanelRouting routing) =>
      PanelRoutingDraft(routing, lineEdits: lines, exitEdits: exits);

  RouteEdits connect(PanelRoutingDraft draft, RouteNode from, int? to) {
    Map<int, PanelRouteEdit> edited(
      Map<int, PanelRouteEdit> edits,
      Map<int, int?> base,
    ) {
      final was = base[from.id];
      final next = {...edits}..remove(from.id);
      return to == was ? next : {...next, from.id: (from: was, to: to)};
    }

    return from.kind == RouteNodeKind.line
        ? RouteEdits(lines: edited(lines, draft.baseLines), exits: exits)
        : RouteEdits(lines: lines, exits: edited(exits, draft.baseExits));
  }

  /// Only the changes [draft] still shows, so that one the panel overtook
  /// cannot come back once the panel returns to what it replaced.
  RouteEdits settle(PanelRoutingDraft draft) => RouteEdits(
    lines: {
      for (final MapEntry(:key, :value) in lines.entries)
        if (draft.lineChanges.containsKey(key)) key: value,
    },
    exits: {
      for (final MapEntry(:key, :value) in exits.entries)
        if (draft.exitChanges.containsKey(key)) key: value,
    },
  );

  /// What is left once the panel took [sent]: changes made meanwhile, now over
  /// the values it took, a change back to the old value among them.
  RouteEdits acknowledge(RouteEdits sent) {
    Map<int, PanelRouteEdit> left(
      Map<int, PanelRouteEdit> edits,
      Map<int, PanelRouteEdit> sent,
    ) => {
      for (final MapEntry(:key, :value) in edits.entries)
        if (!sent.containsKey(key)) key: value,
      for (final MapEntry(:key, :value) in sent.entries)
        if (edits[key] case final edit
            when (edit == null ? value.from : edit.to) != value.to)
          key: (from: value.to, to: edit == null ? value.from : edit.to),
    };
    return RouteEdits(
      lines: left(lines, sent.lines),
      exits: left(exits, sent.exits),
    );
  }
}

PanelWiringProblem? routeProblem(
  PanelRoutingDraft draft,
  RouteNode from,
  int? to,
) => to == null
    ? null
    : from.kind == RouteNodeKind.exit
    ? panelWiringProblem({...draft.exitNext, from.id: to}, first: from.id)
    : panelWiringProblem(draft.exitNext, first: to);

/// One hop of the traffic. It is [live] where an enabled line's traffic gets
/// to, [pending] while drawn but not applied, and [broken] into an exit the
/// server cannot reach.
typedef RouteWire = ({
  RouteNode from,
  RouteNode to,
  bool live,
  bool pending,
  bool broken,
});

extension RouteWireExt on RouteWire {
  bool get canCut => from.sends && to.kind == RouteNodeKind.exit;

  bool get flows => live && !broken;
}

List<RouteWire> routeWires({
  required List<PanelLine> lines,
  required List<PanelExit> exits,
  required PanelRoutingDraft draft,
  Set<int> failed = const {},
}) {
  final carrying = {
    for (final line in lines)
      if (line.enabled)
        ...draft
            .chainFrom(draft.lineExit[line.id])
            .takeWhile((id) => !failed.contains(id)),
  };
  final reached = {...draft.lineExit.values, ...draft.exitNext.values};
  RouteWire hop(RouteNode from, int? to, {bool live = false, bool? pending}) =>
      (
        from: from,
        to: to == null ? internetNode : exitNode(to),
        live: live,
        pending: pending ?? false,
        broken: failed.contains(to),
      );
  return [
    for (final line in lines)
      (
        from: visitorsNode,
        to: lineNode(line.id),
        live: line.enabled,
        pending: false,
        broken: false,
      ),
    for (final line in lines)
      hop(
        lineNode(line.id),
        draft.lineExit[line.id],
        live: line.enabled,
        pending: draft.lineChanges.containsKey(line.id),
      ),
    for (final exit in exits)
      if (draft.exitNext[exit.id] != null || reached.contains(exit.id))
        hop(
          exitNode(exit.id),
          draft.exitNext[exit.id],
          live: carrying.contains(exit.id),
          pending: draft.exitChanges.containsKey(exit.id),
        ),
  ];
}

Set<RouteWire> routeWiresThrough(RouteNode node, List<RouteWire> wires) {
  final on = <RouteWire>{};
  void walk(RouteNode at, {required bool ahead}) {
    for (final wire in wires) {
      if ((ahead ? wire.from : wire.to) == at && on.add(wire)) {
        walk(ahead ? wire.to : wire.from, ahead: ahead);
      }
    }
  }

  walk(node, ahead: true);
  walk(node, ahead: false);
  return on;
}

const routeNodeSize = Size(196, 60);
const _endSize = Size(124, 60);
const _framePad = 20.0;
const _frameHeader = 46.0;
const _linePitch = 86.0;
const _exitPitch = 100.0;
const _columnPitch = 280.0;

/// How large a node is drawn; the server's is the head of its frame.
Size routeSizeOf(RouteNode node) => switch (node.kind) {
  RouteNodeKind.server => Size(
    routeNodeSize.width + 2 * _framePad,
    _frameHeader,
  ),
  RouteNodeKind.line || RouteNodeKind.exit => routeNodeSize,
  RouteNodeKind.visitors || RouteNodeKind.internet => _endSize,
};

/// Each exit's column: how many exits its traffic can already have passed.
Map<int, int> _exitDepths(List<PanelExit> exits, PanelRoutingDraft draft) {
  final depths = {for (final exit in exits) exit.id: 0};
  for (final exit in exits) {
    for (final (index, id) in draft.chainFrom(exit.id).indexed) {
      if (depths[id] case final depth? when depth < index) {
        depths[id] = index;
      }
    }
  }
  return depths;
}

/// The exits by column, in the order that crosses wires least, unused ones last.
List<List<int>> _exitColumns(
  List<PanelLine> lines,
  List<PanelExit> exits,
  PanelRoutingDraft draft,
) {
  if (exits.isEmpty) {
    return const [
      [routeGhostId],
    ];
  }
  final depths = _exitDepths(exits, draft);
  final columns = [
    for (var depth = 0; depth <= depths.values.reduce(math.max); depth++)
      [
        for (final exit in exits)
          if (depths[exit.id] == depth) exit.id,
      ],
  ];
  final rows = <int, double>{};
  for (final column in columns) {
    double weight(int id) {
      final from = [
        for (final (row, line) in lines.indexed)
          if (draft.lineExit[line.id] == id) row - (lines.length - 1) / 2,
        for (final MapEntry(key: exit, value: next) in draft.exitNext.entries)
          if (next == id) ?rows[exit],
      ];
      return from.isEmpty
          ? double.infinity
          : from.reduce((sum, row) => sum + row) / from.length;
    }

    final weights = {for (final id in column) id: weight(id)};
    final order = {for (final (index, id) in column.indexed) id: index};
    column.sort((a, b) {
      final byWeight = weights[a]!.compareTo(weights[b]!);
      return byWeight == 0 ? order[a]! - order[b]! : byWeight;
    });
    for (final (row, id) in column.indexed) {
      rows[id] = row - (column.length - 1) / 2;
    }
  }
  return columns;
}

List<int> _lineIds(List<PanelLine> lines) =>
    lines.isEmpty ? const [routeGhostId] : [for (final line in lines) line.id];

/// Every node laid out in columns, centred on one axis. Spots are what the
/// layout stores: a node's top left, a line's within the server's frame.
Map<RouteNode, Offset> tidyRouteSpots(
  List<PanelLine> lines,
  List<PanelExit> exits,
  PanelRoutingDraft draft,
) {
  final ids = _lineIds(lines);
  final columns = _exitColumns(lines, exits, draft);
  double top(int row, int rows, double pitch) =>
      (row - (rows - 1) / 2) * pitch - routeNodeSize.height / 2;
  final endTop = -_endSize.height / 2;
  return {
    visitorsNode: Offset(0, endTop),
    serverNode: Offset(214, top(0, ids.length, _linePitch) - _frameHeader),
    for (final (row, id) in ids.indexed)
      lineNode(id): Offset(_framePad, _frameHeader + row * _linePitch),
    for (final (depth, column) in columns.indexed)
      for (final (row, id) in column.indexed)
        exitNode(id): Offset(
          530 + depth * _columnPitch,
          exits.isEmpty
              ? top(ids.length, ids.length, _linePitch)
              : top(row, column.length, _exitPitch),
        ),
    internetNode: Offset(530 + columns.length * _columnPitch, endTop),
  };
}

/// Where the web panel puts a node nobody placed, in `defaultLayout` of its
/// `model.ts`, so a layout saved there reads the same here.
Map<RouteNode, Offset> _webRouteSpots(
  List<PanelLine> lines,
  List<PanelExit> exits,
  PanelRoutingDraft draft,
) {
  double column(int index) => 40 + index * 300;
  final ids = _lineIds(lines);
  final middle = 40 + ids.length * 60.0;
  final depths = <int, int>{};
  for (final line in lines) {
    for (final (index, id)
        in draft.chainFrom(draft.lineExit[line.id]).indexed) {
      depths[id] = math.min(depths[id] ?? index, index);
    }
  }
  final rows = <int, int>{};
  final exitSpots = <RouteNode, Offset>{};
  for (final id in exits.isEmpty ? [routeGhostId] : exits.map((e) => e.id)) {
    final depth = depths[id] ?? 0;
    final row = rows[depth] ?? 0;
    rows[depth] = row + 1;
    exitSpots[exitNode(id)] = Offset(column(2 + depth), 40 + row * 130);
  }
  return {
    visitorsNode: Offset(column(0), middle - 50),
    serverNode: Offset(column(1) - 20, 0),
    for (final (row, id) in ids.indexed)
      lineNode(id): Offset(_framePad, 60 + row * 120),
    ...exitSpots,
    internetNode: Offset(
      column(3 + depths.values.fold(0, math.max)),
      middle - 40,
    ),
  };
}

/// Where every node stands: as [saved], or out of the way of those that are.
/// The web panel saves only what was moved, so the rest stands where it has
/// it; a layout saved here is whole, and what came since joins it in line.
Map<RouteNode, Offset> placeRouteNodes(
  PanelGraphLayout saved,
  List<PanelLine> lines,
  List<PanelExit> exits,
  PanelRoutingDraft draft,
) {
  final tidy = tidyRouteSpots(lines, exits, draft);
  final placed = <RouteNode, Offset>{
    for (final node in tidy.keys)
      if (saved.positions[node.layoutKey] case final point?)
        node: Offset(point.x, point.y),
  };
  if (placed.isEmpty) {
    return tidy;
  }
  final whole = [
    visitorsNode,
    serverNode,
    internetNode,
  ].every(placed.containsKey);
  final from = whole ? placed[serverNode]! - tidy[serverNode]! : Offset.zero;
  bool taken(RouteNode node, Rect rect) => placed.entries.any(
    (other) =>
        (other.key.kind == RouteNodeKind.line) ==
            (node.kind == RouteNodeKind.line) &&
        other.key != serverNode &&
        (other.value & routeSizeOf(other.key)).overlaps(rect),
  );
  final rest = whole ? tidy : _webRouteSpots(lines, exits, draft);
  for (final MapEntry(key: node, value: spot) in rest.entries) {
    if (placed.containsKey(node)) {
      continue;
    }
    var at = node.kind == RouteNodeKind.line ? spot : spot + from;
    while (node != serverNode && taken(node, at & routeSizeOf(node))) {
      at = at.translate(0, _linePitch / 2);
    }
    placed[node] = at;
  }
  return placed;
}

PanelGraphLayout routeLayoutOf(Map<RouteNode, Offset> spots) =>
    PanelGraphLayout(
      positions: {
        for (final MapEntry(key: node, value: spot) in spots.entries)
          if (!node.isGhost)
            node.layoutKey: PanelGraphPoint(
              x: spot.dx.roundToDouble(),
              y: spot.dy.roundToDouble(),
            ),
      },
    );

/// The room a line has in the web panel's frame, which holds its lines in.
Offset clampLineSpot(Offset spot, int lines) => Offset(
  spot.dx.clamp(0, 84),
  spot.dy.clamp(
    _frameHeader - 8,
    math.max(1, lines) * 120 + 50 - routeNodeSize.height,
  ),
);

Map<RouteNode, Rect> routeRects(Map<RouteNode, Offset> spots) {
  final server = spots[serverNode]!;
  final rects = {
    for (final MapEntry(key: node, value: spot) in spots.entries)
      if (node != serverNode)
        node:
            (node.kind == RouteNodeKind.line ? server + spot : spot) &
            routeSizeOf(node),
  };
  var frame = server & routeSizeOf(serverNode);
  for (final MapEntry(key: node, value: rect) in rects.entries) {
    if (node.kind == RouteNodeKind.line) {
      frame = Rect.fromLTRB(
        frame.left,
        frame.top,
        math.max(frame.right, rect.right + _framePad),
        math.max(frame.bottom, rect.bottom + _framePad),
      );
    }
  }
  return {serverNode: frame, ...rects};
}

/// Two columns: lines hang under the visitors, the internet under the exits.
({Map<RouteNode, Rect> rects, double height}) narrowRouteRects(
  double width,
  List<PanelLine> lines,
  List<PanelExit> exits,
  PanelRoutingDraft draft,
) {
  final column = math.min(
    (width - narrowRouteLane - _narrowGutter) / 2,
    routeNodeSize.width,
  );
  final size = Size(column, routeNodeSize.height);
  final right = width - narrowRouteLane - column;
  final ids = [
    for (final column in _exitColumns(lines, exits, draft)) ...column,
  ];
  final lineIds = _lineIds(lines);
  final rows = math.max(lineIds.length, ids.length) + 1;
  return (
    rects: {
      visitorsNode: Offset.zero & size,
      for (final (row, id) in lineIds.indexed)
        lineNode(id): Rect.fromLTWH(
          narrowRouteTrunk * 2,
          (row + 1) * _narrowPitch,
          column - narrowRouteTrunk * 2,
          size.height,
        ),
      for (final (row, id) in ids.indexed)
        exitNode(id): Offset(right, row * _narrowPitch) & size,
      internetNode: Offset(right, (rows - 1) * _narrowPitch) & size,
    },
    height: (rows - 1) * _narrowPitch + size.height,
  );
}

/// Right of the exits, where one exit hands on to another in a narrow graph.
const narrowRouteLane = 26.0;

const narrowRouteTrunk = 9.0;
const _narrowGutter = 46.0;
const _narrowPitch = 78.0;

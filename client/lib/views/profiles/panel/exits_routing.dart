import 'package:fl_clash/models/models.dart';

const panelMaxExitHops = 4;

/// An unapplied change of one route, kept with the target it replaced so the
/// change lapses once the panel's own wiring moves on.
typedef PanelRouteEdit = ({int? from, int? to});

/// A chain the panel would refuse: [ids] go round to the first one repeated
/// at their end when [loop], or run past [panelMaxExitHops] otherwise.
typedef PanelWiringProblem = ({bool loop, List<int> ids});

PanelWiringProblem? panelWiringProblem(Map<int, int?> exitNext, {int? first}) {
  for (final start in [?first, ...exitNext.keys]) {
    final ids = <int>[];
    for (int? id = start; id != null; id = exitNext[id]) {
      if (ids.contains(id)) {
        return (loop: true, ids: [...ids, id]);
      }
      ids.add(id);
      if (ids.length > panelMaxExitHops) {
        return (loop: false, ids: ids);
      }
    }
  }
  return null;
}

class PanelRoutingDraft {
  factory PanelRoutingDraft(
    PanelRouting routing, {
    Map<int, PanelRouteEdit> lineEdits = const {},
    Map<int, PanelRouteEdit> exitEdits = const {},
  }) {
    final baseLines = {
      for (final route in routing.lines) route.id: route.exitId,
    };
    final baseExits = {
      for (final route in routing.exits) route.id: route.nextId,
    };
    Map<int, int?> live(Map<int, int?> base, Map<int, PanelRouteEdit> edits) {
      return {
        for (final MapEntry(key: id, value: edit) in edits.entries)
          if (base.containsKey(id) &&
              base[id] == edit.from &&
              edit.to != edit.from &&
              (edit.to == null || baseExits.containsKey(edit.to)))
            id: edit.to,
      };
    }

    final lineChanges = live(baseLines, lineEdits);
    var exitChanges = live(baseExits, exitEdits);
    if (panelWiringProblem({...baseExits, ...exitChanges}) != null) {
      exitChanges = const {};
    }
    return PanelRoutingDraft._(
      baseLines: baseLines,
      baseExits: baseExits,
      lineChanges: lineChanges,
      exitChanges: exitChanges,
    );
  }

  PanelRoutingDraft._({
    required this.baseLines,
    required this.baseExits,
    required this.lineChanges,
    required this.exitChanges,
  }) : lineExit = {...baseLines, ...lineChanges},
       exitNext = {...baseExits, ...exitChanges};

  final Map<int, int?> baseLines;
  final Map<int, int?> baseExits;
  final Map<int, int?> lineChanges;
  final Map<int, int?> exitChanges;
  final Map<int, int?> lineExit;
  final Map<int, int?> exitNext;

  int get pending => lineChanges.length + exitChanges.length;

  PanelRouting get changes => PanelRouting(
    lines: [
      for (final MapEntry(key: id, value: exitId) in lineChanges.entries)
        PanelLineRoute(id: id, exitId: exitId),
    ],
    exits: [
      for (final MapEntry(key: id, value: nextId) in exitChanges.entries)
        PanelExitRoute(id: id, nextId: nextId),
    ],
  );

  List<int> chainFrom(int? first) {
    final ids = <int>[];
    for (
      int? id = first;
      id != null && !ids.contains(id) && ids.length <= panelMaxExitHops;
      id = exitNext[id]
    ) {
      ids.add(id);
    }
    return ids;
  }
}

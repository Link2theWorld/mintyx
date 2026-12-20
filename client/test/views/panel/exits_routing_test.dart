import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/views/profiles/panel/exits_form.dart';
import 'package:fl_clash/views/profiles/panel/exits_routing.dart';
import 'package:flutter_test/flutter_test.dart';

const _routing = PanelRouting(
  lines: [PanelLineRoute(id: 10), PanelLineRoute(id: 11, exitId: 1)],
  exits: [
    PanelExitRoute(id: 1, nextId: 2),
    PanelExitRoute(id: 2),
    PanelExitRoute(id: 3),
  ],
);

void main() {
  test('a draft sends only the routes that still change something', () {
    final draft = PanelRoutingDraft(
      _routing,
      lineEdits: {
        10: (from: null, to: 3),
        11: (from: 2, to: null),
        12: (from: null, to: 1),
      },
      exitEdits: {2: (from: null, to: 3), 3: (from: null, to: 9)},
    );

    expect(draft.pending, 2);
    expect(
      draft.changes,
      const PanelRouting(
        lines: [PanelLineRoute(id: 10, exitId: 3)],
        exits: [PanelExitRoute(id: 2, nextId: 3)],
      ),
    );
    expect(draft.chainFrom(draft.lineExit[11]), [1, 2, 3]);
    expect(draft.chainFrom(draft.lineExit[10]), [3]);
  });

  test('wiring that loops or runs past four exits is refused', () {
    final loop = panelWiringProblem({1: 2, 2: 1}, first: 2);
    expect(loop?.loop, isTrue);
    expect(loop?.ids, [2, 1, 2]);
    final tooLong = panelWiringProblem({1: 2, 2: 3, 3: 4, 4: 5, 5: null});
    expect(tooLong?.loop, isFalse);
    expect(tooLong?.ids, [1, 2, 3, 4, 5]);
    expect(panelWiringProblem({1: 2, 2: 3, 3: 4, 4: null}), isNull);

    final draft = PanelRoutingDraft(
      _routing,
      exitEdits: {2: (from: null, to: 1)},
    );
    expect(draft.pending, 0);
    expect(draft.exitNext, {1: 2, 2: null, 3: null});
  });

  test('reserved takes three bytes as numbers or a WARP client_id', () {
    expect(parsePanelReserved(''), isEmpty);
    expect(parsePanelReserved('12, 34,56'), [12, 34, 56]);
    expect(parsePanelReserved('[1 2 3]'), [1, 2, 3]);
    expect(parsePanelReserved('AQID'), [1, 2, 3]);
    expect(parsePanelReserved('1,2'), isNull);
    expect(parsePanelReserved('1,2,256'), isNull);
  });
}

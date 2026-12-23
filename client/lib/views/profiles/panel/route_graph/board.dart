import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/views/profiles/panel/route_graph/model.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _minScale = 0.35;
const _maxScale = 1.8;

/// A graph of a few nodes is not blown up to fill a large window.
const _maxFitScale = 1.1;
const _wireReach = 9.0;
const _portReach = 20.0;
const _dropReach = 18.0;

/// How far a wire keeps off an exit it passes between two others.
const _laneGap = 20.0;
const _laneRun = 26.0;

/// How much of the graph stays in view however far it is dragged off.
const _keptInView = 90.0;

class RouteTrack {
  RouteTrack(this.wire, this.path);

  final RouteWire wire;
  final Path path;
  late final ui.PathMetric? _metric = path.computeMetrics().firstOrNull;

  double get length => _metric?.length ?? 0;

  Offset at(double distance) =>
      _metric?.getTangentForOffset(distance)?.position ?? Offset.zero;

  Offset get middle => at(length / 2);

  bool isNear(Offset point, double reach) {
    if (!path.getBounds().inflate(reach).contains(point)) {
      return false;
    }
    for (var distance = 0.0; distance <= length; distance += reach / 2) {
      if ((at(distance) - point).distanceSquared <= reach * reach) {
        return true;
      }
    }
    return false;
  }
}

void _curve(Path path, Offset from, Offset to) {
  final across = to.dx - from.dx;
  final bend = across >= 0 ? across / 2 : 12 * math.sqrt(-across);
  path.cubicTo(from.dx + bend, from.dy, to.dx - bend, to.dy, to.dx, to.dy);
}

Offset _onCurve(Offset from, Offset to, double t) {
  final across = to.dx - from.dx;
  final bend = across / 2;
  final u = 1 - t;
  double cubic(double a, double b, double c, double d) =>
      u * u * u * a + 3 * u * u * t * b + 3 * u * t * t * c + t * t * t * d;
  return Offset(
    cubic(from.dx, from.dx + bend, to.dx - bend, to.dx),
    cubic(from.dy, from.dy, to.dy, to.dy),
  );
}

/// The height at which a wire clears every one of [exits], or null when its
/// own curve already does.
double? _laneOf(Offset from, Offset to, List<Rect> exits) {
  bool clear(double y) => exits.every(
    (exit) => y <= exit.top - _laneGap + 4 || y >= exit.bottom + _laneGap - 4,
  );
  final blocked = exits.any(
    (exit) => Iterable<int>.generate(
      23,
      (step) => step + 1,
    ).any((step) => exit.inflate(6).contains(_onCurve(from, to, step / 24))),
  );
  if (!blocked) {
    return null;
  }
  final middle = (from.dy + to.dy) / 2;
  double? lane;
  for (final exit in exits) {
    for (final y in [exit.top - _laneGap, exit.bottom + _laneGap]) {
      if (clear(y) &&
          (lane == null || (y - middle).abs() < (lane - middle).abs())) {
        lane = y;
      }
    }
  }
  return lane;
}

Path _wirePath(Offset from, Offset to, Iterable<Rect> exits) {
  final path = Path()..moveTo(from.dx, from.dy);
  final between = [
    for (final exit in exits)
      if (exit.left > from.dx && exit.right < to.dx) exit,
  ];
  if (between.isNotEmpty) {
    if (_laneOf(from, to, between) case final lane?) {
      final left = between.map((exit) => exit.left).reduce(math.min);
      final right = between.map((exit) => exit.right).reduce(math.max);
      final enter = Offset(
        math.max(from.dx + (left - from.dx) / 2, left - _laneRun),
        lane,
      );
      final leave = Offset(
        math.min(to.dx - (to.dx - right) / 2, right + _laneRun),
        lane,
      );
      _curve(path, from, enter);
      path.lineTo(leave.dx, leave.dy);
      _curve(path, leave, to);
      return path;
    }
  }
  _curve(path, from, to);
  return path;
}

List<RouteTrack> routeTracks(
  Map<RouteNode, Rect> rects,
  List<RouteWire> wires,
) => [
  for (final wire in wires)
    if ((rects[wire.from], rects[wire.to]) case (final from?, final to?))
      RouteTrack(
        wire,
        _wirePath(from.centerRight, to.centerLeft, [
          for (final MapEntry(key: node, value: rect) in rects.entries)
            if (node.kind == RouteNodeKind.exit &&
                node != wire.from &&
                node != wire.to)
              rect,
        ]),
      ),
];

/// The visitors' wires share a trunk down the side of their lines, and a hop
/// past an exit swings out to its right.
List<RouteTrack> narrowRouteTracks(
  Map<RouteNode, Rect> rects,
  List<RouteWire> wires,
) {
  final tracks = <RouteTrack>[];
  for (final wire in wires) {
    final (from, to) = (rects[wire.from], rects[wire.to]);
    if (from == null || to == null) {
      continue;
    }
    if (wire.from == visitorsNode) {
      final x = from.left + narrowRouteTrunk;
      final y = to.center.dy;
      tracks.add(
        RouteTrack(
          wire,
          Path()
            ..moveTo(x, from.bottom)
            ..lineTo(x, y - narrowRouteTrunk)
            ..quadraticBezierTo(x, y, to.left, y),
        ),
      );
      continue;
    }
    if (wire.from.kind == RouteNodeKind.line) {
      tracks.add(
        RouteTrack(wire, _wirePath(from.centerRight, to.centerLeft, const [])),
      );
      continue;
    }
    final (start, end) = (from.centerRight, to.centerRight);
    final swing = math.min(
      narrowRouteLane * 4 / 3 - 4,
      14 + (end.dy - start.dy).abs() * 0.08,
    );
    tracks.add(
      RouteTrack(
        wire,
        Path()
          ..moveTo(start.dx, start.dy)
          ..cubicTo(
            start.dx + swing,
            start.dy,
            end.dx + swing,
            end.dy,
            end.dx,
            end.dy,
          ),
      ),
    );
  }
  return tracks;
}

/// Where everything on the graph is and what the pointer holds, so a drag
/// repaints without building anything again.
class RouteBoard extends ChangeNotifier {
  var _rects = const <RouteNode, Rect>{};
  var _tracks = const <RouteTrack>[];
  var _scale = 1.0;
  var _shift = Offset.zero;
  RouteNode? _pullFrom;
  Offset? _pullAt;
  RouteNode? _pullOver;
  var _blocked = const <RouteNode>{};
  RouteNode? _picked;
  RouteNode? _hovered;
  RouteNode? _litWire;

  Map<RouteNode, Rect> get rects => _rects;

  List<RouteTrack> get tracks => _tracks;

  double get scale => _scale;

  Offset get shift => _shift;

  /// Whose traffic the pointer is drawing a wire for.
  RouteNode? get pullFrom => _pullFrom;

  RouteNode? get picked => _picked;

  /// Leaves [listeners] alone, for a change made while building.
  void arrange(
    Map<RouteNode, Rect> rects,
    List<RouteTrack> tracks, {
    bool notify = true,
  }) {
    _rects = rects;
    _tracks = tracks;
    if (!rects.containsKey(_picked)) {
      _picked = null;
    }
    if (notify) {
      notifyListeners();
    }
  }

  void look(double scale, Offset shift, {bool notify = true}) {
    _scale = scale;
    _shift = shift;
    if (notify) {
      notifyListeners();
    }
  }

  void pick(RouteNode? node, {Set<RouteNode> blocked = const {}}) {
    if (_picked == node && _litWire == null) {
      return;
    }
    _picked = node;
    _blocked = blocked;
    _litWire = null;
    notifyListeners();
  }

  void hover(RouteNode? node) {
    if (_hovered != node) {
      _hovered = node;
      notifyListeners();
    }
  }

  /// Marks the wire out of [from], the one a press would cut.
  void lightWire(RouteNode? from) {
    if (_litWire != from) {
      _litWire = from;
      notifyListeners();
    }
  }

  RouteTrack? get litTrack => _pullFrom == null && _litWire != null
      ? _tracks.where((track) => track.wire.from == _litWire).firstOrNull
      : null;

  void pull(RouteNode from, Offset at, Set<RouteNode> blocked) {
    _pullFrom = from;
    _blocked = blocked;
    _picked = null;
    _litWire = null;
    pullTo(at);
  }

  void pullTo(Offset at) {
    _pullAt = at;
    _pullOver = _rects.entries
        .where(
          (entry) =>
              entry.key.receives &&
              entry.key != _pullFrom &&
              entry.value.inflate(_dropReach).contains(at),
        )
        .map((entry) => entry.key)
        .firstOrNull;
    notifyListeners();
  }

  /// Lets go of the wire: what it was dropped on, if anything takes it.
  RouteNode? drop() {
    final over = _pullOver;
    _pullFrom = null;
    _pullAt = null;
    _pullOver = null;
    _blocked = const {};
    notifyListeners();
    return over;
  }

  Offset toScene(Offset local) => (local - _shift) / _scale;

  Offset toView(Offset scene) => scene * _scale + _shift;

  Rect viewRectOf(RouteNode node) {
    final rect = _rects[node] ?? Rect.zero;
    return Rect.fromPoints(toView(rect.topLeft), toView(rect.bottomRight));
  }

  /// The node whose wire a press at [scene] would draw.
  RouteNode? portAt(Offset scene) => _rects.entries
      .where(
        (entry) =>
            entry.key.sends &&
            !entry.key.isGhost &&
            (entry.value.centerRight - scene).distance <= _portReach,
      )
      .map((entry) => entry.key)
      .firstOrNull;

  RouteNode? nodeAt(Offset scene) => _rects.entries
      .toList()
      .reversed
      .where((entry) => entry.value.contains(scene))
      .map((entry) => entry.key)
      .firstOrNull;

  RouteNode? wireAt(Offset scene) => _tracks
      .where(
        (track) =>
            track.wire.canCut && track.isNear(scene, _wireReach / _scale),
      )
      .map((track) => track.wire.from)
      .firstOrNull;

  static Rect _boundsOf(Map<RouteNode, Rect> rects) =>
      rects.values.reduce((a, b) => a.expandToInclude(b));

  /// The view that shows all of [rects] within [room].
  (double, Offset) fitting(Rect room, Map<RouteNode, Rect> rects) {
    if (rects.isEmpty || room.isEmpty) {
      return (_scale, _shift);
    }
    final bounds = _boundsOf(rects);
    final scale = math
        .min(room.width / bounds.width, room.height / bounds.height)
        .clamp(_minScale, _maxFitScale);
    return (scale, room.center - bounds.center * scale);
  }

  /// The view at [scale] with [anchor] of the graph under [local].
  (double, Offset) zoomed(
    double scale,
    Offset anchor,
    Offset local,
    Size view,
  ) {
    final held = scale.clamp(_minScale, _maxScale);
    final shift = local - anchor * held;
    if (_rects.isEmpty) {
      return (held, shift);
    }
    final bounds = _boundsOf(_rects);
    return (
      held,
      Offset(
        shift.dx.clamp(
          _keptInView - bounds.right * held,
          view.width - _keptInView - bounds.left * held,
        ),
        shift.dy.clamp(
          _keptInView - bounds.bottom * held,
          view.height - _keptInView - bounds.top * held,
        ),
      ),
    );
  }

  double opacityOf(RouteNode node) => _blocked.contains(node) ? 0.32 : 1;

  /// The hops through the node in hand, which stand out from the others.
  Set<RouteWire>? get _traced {
    final node = _pullFrom ?? _picked ?? _hovered;
    return node == null || node == visitorsNode || node == internetNode
        ? null
        : routeWiresThrough(node, [for (final track in _tracks) track.wire]);
  }
}

@immutable
class RoutePalette {
  const RoutePalette({
    required this.live,
    required this.idle,
    required this.pending,
    required this.broken,
    required this.accent,
    required this.dots,
    required this.frame,
  });

  factory RoutePalette.of(BuildContext context) {
    final colorScheme = context.colorScheme;
    final page = context.surfaceLevel.colorOf(colorScheme);
    return RoutePalette(
      live: Color.alphaBlend(colorScheme.primary.withValues(alpha: 0.4), page),
      idle: colorScheme.outlineVariant,
      pending: colorScheme.warning,
      broken: colorScheme.error,
      accent: colorScheme.primary,
      dots: colorScheme.onSurface.withValues(alpha: 0.1),
      frame: context.raisedSurfaceLevel.colorOf(colorScheme),
    );
  }

  final Color live;
  final Color idle;
  final Color pending;
  final Color broken;
  final Color accent;
  final Color dots;
  final Color frame;

  Color wire(RouteWire wire) => wire.broken
      ? broken
      : wire.pending
      ? pending
      : wire.live
      ? live
      : idle;

  Color bead(RouteWire wire) => wire.pending ? pending : accent;

  @override
  bool operator ==(Object other) =>
      other is RoutePalette &&
      other.live == live &&
      other.idle == idle &&
      other.pending == pending &&
      other.broken == broken &&
      other.accent == accent &&
      other.dots == dots &&
      other.frame == frame;

  @override
  int get hashCode =>
      Object.hash(live, idle, pending, broken, accent, dots, frame);
}

abstract class _BoardPainter extends CustomPainter {
  _BoardPainter(this.board, this.palette, {Listenable? repaint})
    : super(repaint: repaint ?? board);

  final RouteBoard board;
  final RoutePalette palette;

  void enterScene(Canvas canvas) => canvas
    ..translate(board.shift.dx, board.shift.dy)
    ..scale(board.scale);

  @override
  bool shouldRepaint(_BoardPainter oldDelegate) =>
      oldDelegate.board != board || oldDelegate.palette != palette;
}

const _wireWidth = 2.6;
const _dash = 7.0;
const _dashGap = 6.0;

/// The dotted ground, the server's frame and the wires, under the nodes.
class RouteWiresPainter extends _BoardPainter {
  RouteWiresPainter(super.board, super.palette);

  static const _gridStep = 24.0;

  void _paintGrid(Canvas canvas, Size size) {
    var step = _gridStep * board.scale;
    if (step < 14) {
      step *= 2;
    }
    final points = <Offset>[
      for (var x = board.shift.dx % step; x < size.width; x += step)
        for (var y = board.shift.dy % step; y < size.height; y += step)
          Offset(x, y),
    ];
    canvas.drawPoints(
      ui.PointMode.points,
      points,
      Paint()
        ..color = palette.dots
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 2,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final frame = board.rects[serverNode];
    if (frame != null) {
      _paintGrid(canvas, size);
    }
    enterScene(canvas);
    if (frame != null) {
      canvas.drawRSuperellipse(
        RSuperellipse.fromRectAndRadius(
          frame,
          const Radius.circular(AppCorner.xl),
        ),
        Paint()..color = palette.frame,
      );
    }
    final traced = board._traced;
    final lit = board.litTrack;
    int rank(RouteTrack track) =>
        (traced?.contains(track.wire) == true ? 2 : 0) +
        (track.wire.flows ? 1 : 0);
    for (final track in [...board.tracks]..sort((a, b) => rank(a) - rank(b))) {
      final wire = track.wire;
      final color = palette.wire(wire);
      _paintWire(
        canvas,
        track,
        traced != null && !traced.contains(wire)
            ? color.withValues(alpha: color.a * 0.25)
            : identical(track, lit) || (traced != null && wire.flows)
            ? palette.bead(wire)
            : color,
        wider: identical(track, lit),
      );
    }
  }

  void _paintWire(
    Canvas canvas,
    RouteTrack track,
    Color color, {
    required bool wider,
  }) {
    final wire = track.wire;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = wider ? _wireWidth + 1.4 : _wireWidth
      ..color = color;
    if (wire.flows && !wire.pending) {
      canvas.drawPath(track.path, stroke);
      return;
    }
    final dashes = Path();
    final metric = track._metric;
    if (metric == null) {
      return;
    }
    for (var at = 0.0; at < metric.length; at += _dash + _dashGap) {
      dashes.addPath(metric.extractPath(at, at + _dash), Offset.zero);
    }
    canvas.drawPath(dashes, stroke);
  }
}

/// The wire being drawn and what it can be dropped on, over the nodes.
class RoutePullPainter extends _BoardPainter {
  RoutePullPainter(super.board, super.palette);

  void _ring(Canvas canvas, Rect rect, Color color, double width) =>
      canvas.drawRSuperellipse(
        RSuperellipse.fromRectAndRadius(
          rect.inflate(width / 2),
          const Radius.circular(AppCorner.lg),
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..color = color,
      );

  @override
  void paint(Canvas canvas, Size size) {
    enterScene(canvas);
    if (board.picked case final picked? when board.rects[picked] != null) {
      _ring(canvas, board.rects[picked]!, palette.accent, 2.4);
    }
    final from = board.pullFrom;
    final at = board._pullAt;
    final source = from == null ? null : board.rects[from];
    if (source == null || at == null) {
      return;
    }
    final over = board._pullOver;
    final refused = board._blocked.contains(over);
    for (final MapEntry(key: node, value: rect) in board.rects.entries) {
      if (node.receives && node != from && !board._blocked.contains(node)) {
        _ring(
          canvas,
          rect,
          node == over
              ? palette.accent
              : palette.accent.withValues(alpha: 0.35),
          node == over ? 3 : 1.6,
        );
      }
    }
    final end = over == null || refused ? at : board.rects[over]!.centerLeft;
    final color = refused ? palette.broken : palette.accent;
    final path = Path()..moveTo(source.right, source.center.dy);
    _curve(path, source.centerRight, end);
    canvas
      ..drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = _wireWidth + 0.8
          ..color = color,
      )
      ..drawCircle(end, 6, Paint()..color = color);
  }
}

/// Beads running along the wires traffic takes. They stop with the page that
/// shows them, and never start where animations are off.
class RouteFlow extends ConsumerStatefulWidget {
  const RouteFlow({
    super.key,
    required this.board,
    required this.palette,
    required this.flows,
  });

  final RouteBoard board;
  final RoutePalette palette;
  final bool flows;

  @override
  ConsumerState<RouteFlow> createState() => _RouteFlowState();
}

class _RouteFlowState extends ConsumerState<RouteFlow> {
  /// A timer rather than a ticker: this runs for as long as the page is up,
  /// and what waits for the tickers to stop would wait for good.
  static const _tick = Duration(milliseconds: 33);
  static const _pace = 42.0;

  final _travelled = ValueNotifier(0.0);
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _travelled.dispose();
    super.dispose();
  }

  void _run(bool flows) {
    if (flows == (_timer != null)) {
      return;
    }
    _timer?.cancel();
    _timer = flows
        ? Timer.periodic(
            _tick,
            (_) => _travelled.value +=
                _pace * _tick.inMilliseconds / Duration.millisecondsPerSecond,
          )
        : null;
  }

  @override
  Widget build(BuildContext context) {
    final still = context.disableAnimations;
    _run(
      widget.flows &&
          !still &&
          PageActivityScope.isActiveOf(context) &&
          TickerMode.valuesOf(context).enabled &&
          ref.watch(appVisibleProvider),
    );
    return CustomPaint(
      painter: _FlowPainter(
        widget.board,
        widget.palette,
        _travelled,
        shown: widget.flows && !still,
      ),
    );
  }
}

class _FlowPainter extends _BoardPainter {
  _FlowPainter(
    super.board,
    super.palette,
    this.travelled, {
    required this.shown,
  }) : super(repaint: Listenable.merge([board, travelled]));

  static const _gap = 64.0;

  final ValueListenable<double> travelled;
  final bool shown;

  @override
  void paint(Canvas canvas, Size size) {
    if (!shown) {
      return;
    }
    enterScene(canvas);
    final beads = <Color, List<Offset>>{};
    final traced = board._traced;
    for (final track in board.tracks) {
      if (track.wire.flows && traced?.contains(track.wire) != false) {
        final points = beads[palette.bead(track.wire)] ??= [];
        for (var at = travelled.value % _gap; at < track.length; at += _gap) {
          points.add(track.at(at));
        }
      }
    }
    for (final MapEntry(key: color, value: points) in beads.entries) {
      canvas.drawPoints(
        ui.PointMode.points,
        points,
        Paint()
          ..color = color
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 6,
      );
    }
  }

  @override
  bool shouldRepaint(_FlowPainter oldDelegate) =>
      super.shouldRepaint(oldDelegate) || oldDelegate.shown != shown;
}

/// Places the nodes, in [nodes]' order, then the button that cuts a wire.
class RouteNodesDelegate extends FlowDelegate {
  RouteNodesDelegate(this.board, this.nodes, {required this.sizes})
    : super(repaint: board);

  static const _cutSize = 34.0;

  final RouteBoard board;
  final List<RouteNode> nodes;

  /// The size of each node as built; a drag never changes one.
  final List<Size> sizes;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) =>
      BoxConstraints.tight(
        i >= nodes.length ? const Size.square(_cutSize) : sizes[i],
      );

  @override
  void paintChildren(FlowPaintingContext context) {
    for (var i = 0; i < context.childCount; i++) {
      if (i >= nodes.length) {
        if (board.litTrack case final track?) {
          final at =
              board.toView(track.middle) -
              const Offset(_cutSize / 2, _cutSize / 2);
          context.paintChild(
            i,
            transform: Matrix4.translationValues(at.dx, at.dy, 0),
          );
        }
        continue;
      }
      final rect = board.rects[nodes[i]];
      if (rect == null) {
        continue;
      }
      final at = board.toView(rect.topLeft);
      context.paintChild(
        i,
        transform: Matrix4.translationValues(at.dx, at.dy, 0)
          ..scaleByDouble(board.scale, board.scale, 1, 1),
        opacity: board.opacityOf(nodes[i]),
      );
    }
  }

  @override
  bool shouldRelayout(RouteNodesDelegate oldDelegate) =>
      !listEquals(oldDelegate.nodes, nodes) ||
      !listEquals(oldDelegate.sizes, sizes);

  @override
  bool shouldRepaint(RouteNodesDelegate oldDelegate) =>
      oldDelegate.board != board || shouldRelayout(oldDelegate);
}

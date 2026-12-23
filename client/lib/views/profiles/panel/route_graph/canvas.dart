import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/route_graph/board.dart';
import 'package:fl_clash/views/profiles/panel/route_graph/model.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// What the graph shows and what it answers with, however wide it is.
@immutable
class RouteScene {
  const RouteScene({
    required this.board,
    required this.wires,
    required this.tiles,
    required this.blockedFrom,
    required this.onConnect,
    required this.onCut,
    required this.onTap,
    required this.onPick,
  });

  final RouteBoard board;
  final List<RouteWire> wires;
  final Map<RouteNode, Widget> tiles;

  /// The nodes a wire out of `from` cannot end at.
  final Set<RouteNode> Function(RouteNode from) blockedFrom;
  final void Function(RouteNode from, RouteNode to) onConnect;
  final ValueChanged<RouteNode> onCut;
  final ValueChanged<RouteNode> onTap;

  /// Called after the board's pick changed.
  final VoidCallback onPick;

  void unpick() {
    board.pick(null);
    onPick();
  }
}

class _RouteSurface extends StatelessWidget {
  const _RouteSurface({
    required this.scene,
    required this.sizeOf,
    required this.onCut,
  });

  final RouteScene scene;
  final Size Function(RouteNode node) sizeOf;
  final VoidCallback onCut;

  @override
  Widget build(BuildContext context) {
    final RouteScene(:board, :tiles, :wires) = scene;
    final palette = RoutePalette.of(context);
    final colorScheme = context.colorScheme;
    final nodes = tiles.keys.toList();
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: CustomPaint(painter: RouteWiresPainter(board, palette)),
        ),
        RepaintBoundary(
          child: RouteFlow(
            board: board,
            palette: palette,
            flows: wires.any((wire) => wire.flows),
          ),
        ),
        MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.15,
          child: Flow(
            delegate: RouteNodesDelegate(
              board,
              nodes,
              sizes: [for (final node in nodes) sizeOf(node)],
            ),
            children: [
              for (final MapEntry(key: node, value: tile) in tiles.entries)
                KeyedSubtree(key: ValueKey(node), child: tile),
              if (board.litTrack != null)
                IconButton.filled(
                  key: const ValueKey('cut'),
                  tooltip: context.appLocalizations.disconnect,
                  iconSize: 18,
                  padding: EdgeInsets.zero,
                  style: ButtonStyle(
                    backgroundColor: WidgetStatePropertyAll(colorScheme.error),
                    foregroundColor: WidgetStatePropertyAll(
                      colorScheme.onError,
                    ),
                  ),
                  onPressed: onCut,
                  icon: const GlyphIcon(AppGlyphs.cut, fill: 1),
                ),
            ],
          ),
        ),
        IgnorePointer(
          child: RepaintBoundary(
            child: CustomPaint(painter: RoutePullPainter(board, palette)),
          ),
        ),
      ],
    );
  }
}

enum _Hold { wire, node, view }

/// The graph spread out on a plane that pans and zooms. Its nodes can be put
/// anywhere, and a wire is drawn from the dot of a line or an exit.
class RouteCanvas extends StatefulWidget {
  const RouteCanvas({
    super.key,
    required this.scene,
    required this.spots,
    required this.padding,
    required this.cardOf,
    required this.onMoved,
    required this.onTidy,
    required this.onUndo,
    required this.overlay,
  });

  final RouteScene scene;
  final Map<RouteNode, Offset> spots;

  /// The room other things take over the plane's edges.
  final EdgeInsets padding;
  final Widget? Function(RouteNode node) cardOf;
  final ValueChanged<Map<RouteNode, Offset>> onMoved;
  final VoidCallback onTidy;
  final VoidCallback? onUndo;

  /// Lays what floats over the plane, with the buttons that move the view.
  final List<Widget> Function(Widget tools) overlay;

  @override
  State<RouteCanvas> createState() => _RouteCanvasState();
}

class _RouteCanvasState extends State<RouteCanvas>
    with SingleTickerProviderStateMixin {
  static const _cutReach = 24.0;
  static const _zoomStep = 1.3;

  late final AnimationController _glide;
  final _cursor = ValueNotifier<MouseCursor>(MouseCursor.defer);
  final _focusNode = FocusNode();
  late Map<RouteNode, Offset> _spots = widget.spots;
  Size _size = Size.zero;

  /// Whether the view still shows all of the graph, as it opened.
  bool _fitted = true;
  ({Map<RouteNode, Rect> rects, double scale, Offset shift})? _from;
  ({Map<RouteNode, Rect> rects, double scale, Offset shift})? _to;

  /// Where the finger or button came down; null for a trackpad's gesture.
  Offset? _down;
  _Hold? _hold;
  RouteNode? _held;
  Offset _heldAt = Offset.zero;
  double _heldScale = 1;

  RouteScene get _scene => widget.scene;

  RouteBoard get _board => widget.scene.board;

  Rect get _room => widget.padding.deflateRect(Offset.zero & _size);

  @override
  void initState() {
    super.initState();
    _glide = AnimationController(vsync: this)..addListener(_glideOn);
  }

  @override
  void didUpdateWidget(RouteCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_hold != _Hold.node && !mapEquals(widget.spots, _spots)) {
      _spots = widget.spots;
      _settle();
    } else if (!listEquals(_scene.wires, oldWidget.scene.wires)) {
      _board.arrange(_board.rects, routeTracks(_board.rects, _scene.wires));
    }
  }

  @override
  void dispose() {
    _glide.dispose();
    _cursor.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _resize(Size size) {
    if (size == _size) {
      return;
    }
    final first = _size == Size.zero;
    _size = size;
    if (!first && !_fitted) {
      return;
    }
    _glide.stop();
    final rects = routeRects(_spots);
    final (scale, shift) = _board.fitting(_room, rects);
    _board
      ..look(scale, shift, notify: false)
      ..arrange(rects, routeTracks(rects, _scene.wires), notify: false);
  }

  void _settle() {
    final rects = routeRects(_spots);
    final (scale, shift) = _fitted
        ? _board.fitting(_room, rects)
        : (_board.scale, _board.shift);
    _glideTo(rects, scale, shift);
  }

  void _glideTo(Map<RouteNode, Rect> rects, double scale, Offset shift) {
    if (_size == Size.zero) {
      return;
    }
    _from = (rects: _board.rects, scale: _board.scale, shift: _board.shift);
    _to = (rects: rects, scale: scale, shift: shift);
    _glide
      ..duration = context.motionDuration(commonDuration)
      ..forward(from: 0);
  }

  void _glideOn() {
    final (from, to) = (_from, _to);
    if (from == null || to == null) {
      return;
    }
    final t = Curves.easeOutCubic.transform(_glide.value);
    final rects = {
      for (final MapEntry(key: node, value: rect) in to.rects.entries)
        node: Rect.lerp(from.rects[node] ?? rect, rect, t)!,
    };
    _board
      ..look(
        lerpDouble(from.scale, to.scale, t)!,
        Offset.lerp(from.shift, to.shift, t)!,
        notify: false,
      )
      ..arrange(rects, routeTracks(rects, _scene.wires));
  }

  void _showAll() {
    _fitted = true;
    _settle();
  }

  void _tidy() {
    _fitted = true;
    widget.onTidy();
  }

  void _zoomBy(double factor) {
    final center = _room.center;
    _fitted = false;
    final (scale, shift) = _board.zoomed(
      _board.scale * factor,
      _board.toScene(center),
      center,
      _size,
    );
    _glideTo(_board.rects, scale, shift);
  }

  void _light(RouteNode? from) {
    final before = _board.litTrack;
    _board.lightWire(from);
    if (!identical(before, _board.litTrack)) {
      setState(() {});
    }
  }

  void _cut() {
    if (_board.litTrack?.wire.from case final from?) {
      _light(null);
      _scene.onCut(from);
    }
  }

  void _start(ScaleStartDetails details) {
    _glide.stop();
    final down = _down;
    final at = down == null ? null : _board.toScene(down);
    final port = at == null || details.pointerCount > 1
        ? null
        : _board.portAt(at);
    final node = at == null || details.pointerCount > 1
        ? null
        : _board.nodeAt(at);
    if (port != null) {
      _hold = _Hold.wire;
      _held = port;
      setState(() {
        _board.pull(
          port,
          _board.toScene(details.localFocalPoint),
          _scene.blockedFrom(port),
        );
      });
      _scene.onPick();
    } else if (node != null && !node.isGhost && at != null) {
      _hold = _Hold.node;
      _held = node;
      _heldAt = at - _spots[node]!;
      _spots = {..._spots};
      _fitted = false;
    } else {
      _hold = _Hold.view;
      _heldAt = _board.toScene(details.localFocalPoint);
      _heldScale = _board.scale;
    }
  }

  void _move(ScaleUpdateDetails details) {
    final at = _board.toScene(details.localFocalPoint);
    switch (_hold) {
      case _Hold.wire:
        _board.pullTo(at);
      case _Hold.node:
        final node = _held!;
        final spot = at - _heldAt;
        _spots[node] = node.kind == RouteNodeKind.line
            ? clampLineSpot(
                spot,
                _spots.keys
                    .where((other) => other.kind == RouteNodeKind.line)
                    .length,
              )
            : spot;
        final rects = routeRects(_spots);
        _board.arrange(rects, routeTracks(rects, _scene.wires));
      case _Hold.view:
        _fitted = false;
        final (scale, shift) = _board.zoomed(
          _heldScale * details.scale,
          _heldAt,
          details.localFocalPoint,
          _size,
        );
        _board.look(scale, shift);
      case null:
    }
  }

  void _end(ScaleEndDetails details) {
    final (hold, held) = (_hold, _held);
    _hold = null;
    _held = null;
    switch (hold) {
      case _Hold.wire:
        final to = _board.drop();
        if (to != null && details.pointerCount == 0) {
          _scene.onConnect(held!, to);
        }
      case _Hold.node:
        widget.onMoved(_spots);
      case _Hold.view || null:
    }
  }

  void _tap(TapUpDetails details) {
    final at = _board.toScene(details.localPosition);
    final node = _board.portAt(at) ?? _board.nodeAt(at);
    if (node != null && node != serverNode) {
      _light(null);
      _scene.onTap(node);
      return;
    }
    if (_board.picked != null) {
      _scene.unpick();
    }
    _light(_board.wireAt(at));
  }

  void _hover(PointerHoverEvent event) {
    final at = _board.toScene(event.localPosition);
    final port = _board.portAt(at);
    final node = port ?? _board.nodeAt(at);
    final lit = _board.litTrack;
    final onNode = node != null && node != serverNode;
    final overCut =
        lit != null &&
        (_board.toView(lit.middle) - event.localPosition).distance < _cutReach;
    final wire = onNode && !overCut
        ? null
        : overCut
        ? lit.wire.from
        : _board.wireAt(at);
    _board.hover(onNode ? node : null);
    _light(wire);
    _cursor.value = port != null
        ? SystemMouseCursors.precise
        : onNode || wire != null
        ? SystemMouseCursors.click
        : MouseCursor.defer;
  }

  void _leave(PointerExitEvent _) {
    _board.hover(null);
    _light(null);
  }

  void _wheel(PointerSignalEvent event) {
    if (event is! PointerScrollEvent && event is! PointerScaleEvent) {
      return;
    }
    GestureBinding.instance.pointerSignalResolver.register(event, (event) {
      final factor = switch (event) {
        PointerScrollEvent(:final scrollDelta) => math.exp(
          -scrollDelta.dy / 400,
        ),
        PointerScaleEvent(:final scale) => scale,
        _ => 1.0,
      };
      _glide.stop();
      _fitted = false;
      final (scale, shift) = _board.zoomed(
        _board.scale * factor,
        _board.toScene(event.localPosition),
        event.localPosition,
        _size,
      );
      _board.look(scale, shift);
    });
  }

  KeyEventResult _key(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    final undo = widget.onUndo;
    if (undo != null &&
        controlSingleActivator(
          LogicalKeyboardKey.keyZ,
        ).accepts(event, HardwareKeyboard.instance)) {
      undo();
      return KeyEventResult.handled;
    }
    switch (event.logicalKey) {
      case LogicalKeyboardKey.delete || LogicalKeyboardKey.backspace
          when _board.litTrack != null:
        _cut();
      case LogicalKeyboardKey.escape
          when _board.litTrack != null || _board.picked != null:
        _light(null);
        _scene.unpick();
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final picked = _board.picked;
    final card = picked == null ? null : widget.cardOf(picked);
    final gestures = <Type, GestureRecognizerFactory>{
      ScaleGestureRecognizer:
          GestureRecognizerFactoryWithHandlers<ScaleGestureRecognizer>(
            () => ScaleGestureRecognizer(debugOwner: this),
            (recognizer) => recognizer
              ..dragStartBehavior = DragStartBehavior.down
              ..onStart = _start
              ..onUpdate = _move
              ..onEnd = _end,
          ),
      TapGestureRecognizer:
          GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
            () => TapGestureRecognizer(debugOwner: this),
            (recognizer) => recognizer.onTapUp = _tap,
          ),
    };
    return LayoutBuilder(
      builder: (context, constraints) {
        _resize(constraints.biggest);
        return Focus(
          focusNode: _focusNode,
          autofocus: true,
          onKeyEvent: _key,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ValueListenableBuilder(
                valueListenable: _cursor,
                builder: (_, cursor, child) => MouseRegion(
                  cursor: cursor,
                  onHover: _hover,
                  onExit: _leave,
                  child: child,
                ),
                child: Listener(
                  onPointerDown: (event) {
                    _down = event.localPosition;
                    _focusNode.requestFocus();
                  },
                  onPointerPanZoomStart: (_) => _down = null,
                  onPointerSignal: _wheel,
                  child: RawGestureDetector(
                    behavior: HitTestBehavior.opaque,
                    gestures: gestures,
                    child: _RouteSurface(
                      scene: _scene,
                      sizeOf: routeSizeOf,
                      onCut: _cut,
                    ),
                  ),
                ),
              ),
              ...widget.overlay(
                _ViewTools(
                  onZoomIn: () => _zoomBy(_zoomStep),
                  onZoomOut: () => _zoomBy(1 / _zoomStep),
                  onShowAll: _showAll,
                  onTidy: _tidy,
                ),
              ),
              if (picked != null && card != null)
                CustomSingleChildLayout(
                  delegate: _CardSpot(_board, picked, widget.padding),
                  child: FadeScaleEnterBox(key: ValueKey(picked), child: card),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Beside the node it is about, on whichever side has the room.
class _CardSpot extends SingleChildLayoutDelegate {
  _CardSpot(this.board, this.node, this.padding) : super(relayout: board);

  static const _width = 256.0;
  static const _gap = 16.0;
  static const _margin = 12.0;

  final RouteBoard board;
  final RouteNode node;
  final EdgeInsets padding;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(
        minWidth: _width,
        maxWidth: _width,
        maxHeight: constraints.maxHeight,
      );

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final rect = board.viewRectOf(node);
    final right = rect.right + _gap;
    final left = rect.left - _gap - childSize.width;
    final beside = right + childSize.width <= size.width - _margin
        ? right
        : left >= _margin
        ? left
        : null;
    double within(double at, double low, double high) =>
        at.clamp(low, math.max(low, high));
    return Offset(
      beside ??
          within(
            rect.center.dx - childSize.width / 2,
            _margin,
            size.width - _margin - childSize.width,
          ),
      within(
        beside == null
            ? rect.bottom + _gap
            : rect.center.dy - childSize.height / 2,
        padding.top,
        size.height - _margin - childSize.height,
      ),
    );
  }

  @override
  bool shouldRelayout(_CardSpot oldDelegate) =>
      oldDelegate.node != node || oldDelegate.padding != padding;
}

class _ViewTools extends StatelessWidget {
  const _ViewTools({
    required this.onZoomIn,
    required this.onZoomOut,
    required this.onShowAll,
    required this.onTidy,
  });

  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;
  final VoidCallback onShowAll;
  final VoidCallback onTidy;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final colorScheme = context.colorScheme;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: SurfaceLevel.floatingOf(colorScheme).colorOf(colorScheme),
        shape: AppShape.full,
        shadows: dockShadows(colorScheme),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (glyph, tooltip, onPressed) in [
              (AppGlyphs.remove, l.panelRouteZoomOut, onZoomOut),
              (AppGlyphs.add, l.panelRouteZoomIn, onZoomIn),
              (AppGlyphs.target, l.panelRouteShowAll, onShowAll),
              (AppGlyphs.dashboard, l.panelRouteTidy, onTidy),
            ])
              IconButton(
                tooltip: tooltip,
                onPressed: onPressed,
                iconSize: 20,
                icon: GlyphIcon(glyph),
              ),
          ],
        ),
      ),
    );
  }
}

/// The graph in two columns: a tap picks a line or an exit, and the next tap
/// says where its traffic goes.
class RouteColumns extends StatefulWidget {
  const RouteColumns({super.key, required this.scene, required this.layoutOf});

  final RouteScene scene;
  final ({Map<RouteNode, Rect> rects, double height}) Function(double width)
  layoutOf;

  @override
  State<RouteColumns> createState() => _RouteColumnsState();
}

class _RouteColumnsState extends State<RouteColumns> {
  double _width = 0;
  double _height = 0;

  RouteBoard get _board => widget.scene.board;

  void _arrange({required bool notify}) {
    final (:rects, :height) = widget.layoutOf(_width);
    _height = height;
    _board
      ..look(1, Offset.zero, notify: false)
      ..arrange(
        rects,
        narrowRouteTracks(rects, widget.scene.wires),
        notify: notify,
      );
  }

  @override
  void didUpdateWidget(RouteColumns oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_width > 0) {
      _arrange(notify: true);
    }
  }

  void _light(RouteNode? from) {
    setState(() {
      _board.lightWire(from);
    });
  }

  void _cut() {
    if (_board.litTrack?.wire.from case final from?) {
      _light(null);
      widget.scene.onCut(from);
    }
  }

  void _tap(TapUpDetails details) {
    final at = details.localPosition;
    final node = _board.nodeAt(at);
    if (node != null) {
      widget.scene.onTap(node);
      return;
    }
    final wire = _board.picked == null ? _board.wireAt(at) : null;
    widget.scene.unpick();
    _light(wire);
  }

  @override
  Widget build(BuildContext context) {
    return WidthBuilder(
      builder: (context, width) {
        if (width != _width) {
          _width = width;
          _arrange(notify: false);
        }
        return SizedBox(
          height: _height,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: _tap,
            child: _RouteSurface(
              scene: widget.scene,
              sizeOf: (node) => _board.rects[node]?.size ?? Size.zero,
              onCut: _cut,
            ),
          ),
        );
      },
    );
  }
}

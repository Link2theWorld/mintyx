import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show FontFeature, ImageFilter;

import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';

const panelMenuBarHeight = 32.0;
const _itemHeight = 24.0;
const _edgeInset = 10.0;

/// The bar across the top of the desktop, frosted over the wallpaper: menus
/// at its start, status items at its end, clear of the window's own controls.
class PanelMenuBar extends StatelessWidget {
  const PanelMenuBar({
    super.key,
    required this.leading,
    required this.trailing,
  });

  final List<Widget> leading;
  final List<Widget> trailing;

  static double heightOf(BuildContext context) =>
      math.max(panelMenuBarHeight, ViewScope.windowControlsOf(context).height);

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final dark = colorScheme.brightness == Brightness.dark;
    final controls = ViewScope.windowControlsOf(context);
    return SizedBox(
      height: heightOf(context),
      child: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
          child: ColoredBox(
            color: (dark ? Colors.black : Colors.white).withValues(
              alpha: dark ? 0.34 : 0.46,
            ),
            child: Padding(
              padding: EdgeInsetsDirectional.only(
                start: math.max(controls.width, _edgeInset),
                end: _edgeInset,
              ),
              child: DefaultTextStyle.merge(
                style: AppTextStyle.footnote
                    .of(context)
                    .copyWith(color: colorScheme.onSurface),
                child: Row(
                  spacing: 2,
                  children: [...leading, const Spacer(), ...trailing],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A menu bar item: its menu drops from under it, as a macOS menu does, or
/// it acts at once.
class PanelMenuBarItem extends StatefulWidget {
  const PanelMenuBarItem({
    super.key,
    required this.child,
    required this.label,
    this.glyphOnly = false,
    this.menu,
    this.onPressed,
  });

  final Widget child;

  /// What it reads as, for one that shows only a glyph or a reading.
  final String label;

  /// Whether it shows only a glyph, whose [label] hovering it then shows.
  final bool glyphOnly;
  final List<PopupMenuItem> Function()? menu;
  final VoidCallback? onPressed;

  @override
  State<PanelMenuBarItem> createState() => _PanelMenuBarItemState();
}

class _PanelMenuBarItemState extends State<PanelMenuBarItem> {
  var _hovered = false;
  var _open = false;

  Future<void> _openMenu() async {
    final items = widget.menu?.call();
    final navigator = Navigator.of(context);
    final navigatorBox = navigator.context.findRenderObject();
    final box = context.findRenderObject();
    if (items == null ||
        items.isEmpty ||
        navigatorBox is! RenderBox ||
        box is! RenderBox) {
      return;
    }
    final rect = MatrixUtils.transformRect(
      box.getTransformTo(navigatorBox),
      Offset.zero & box.size,
    );
    setState(() => _open = true);
    await navigator.push(
      AnchoredPopupRoute<void>(
        barrierLabel: UiLocalizations.of(context).close,
        placement: PopupPlacement.belowPoint,
        anchorOf: () => Offset(rect.left, rect.bottom + 4) & Size.zero,
        builder: (_) => PopupMenu(items: items),
      ),
    );
    if (mounted) {
      setState(() => _open = false);
    }
  }

  void _press() {
    if (widget.menu != null) {
      unawaited(_openMenu());
      return;
    }
    widget.onPressed?.call();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final enabled = widget.menu != null || widget.onPressed != null;
    final highlight = _open
        ? 0.16
        : _hovered && enabled
        ? 0.08
        : 0.0;
    final item = Semantics(
      button: true,
      enabled: enabled,
      label: widget.glyphOnly ? null : widget.label,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: enabled ? _press : null,
          child: DecoratedBox(
            decoration: ShapeDecoration(
              shape: AppShape.xs,
              color: colorScheme.onSurface.withValues(alpha: highlight),
            ),
            child: SizedBox(
              height: _itemHeight,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Center(
                  widthFactor: 1,
                  child: ExcludeSemantics(child: widget.child),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (!widget.glyphOnly) {
      return item;
    }
    return Tooltip(message: widget.label, child: item);
  }
}

/// The time on a 24 hour clock, kept to the minute.
class PanelMenuBarClock extends StatefulWidget {
  const PanelMenuBarClock({super.key});

  @override
  State<PanelMenuBarClock> createState() => _PanelMenuBarClockState();
}

class _PanelMenuBarClockState extends State<PanelMenuBarClock> {
  Timer? _timer;
  var _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _schedule() {
    final now = DateTime.now();
    final next = DateTime(
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute,
    ).add(const Duration(minutes: 1));
    _timer = Timer(next.difference(now), () {
      if (!mounted) {
        return;
      }
      setState(() => _now = DateTime.now());
      _schedule();
    });
  }

  @override
  Widget build(BuildContext context) {
    String two(int value) => value.toString().padLeft(2, '0');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Text(
        '${two(_now.hour)}:${two(_now.minute)}',
        style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
      ),
    );
  }
}

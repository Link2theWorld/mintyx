import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/views/profiles/panel/desktop/desktop_apps.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

const _icon = 52.0;
const _minIcon = 30.0;
const _peak = 1.55;
const _gap = 6.0;
const _pad = 7.0;
const _separator = 13.0;
const _bottom = 8.0;
const _sideMargin = 24.0;
const _dot = 4.0;
const _corner = 22.0;
const _bounceHeight = 18.0;
const _labelGap = 10.0;

/// The swell around the pointer reaches this many resting icons out.
const _reach = 2.6;

/// The height the dock keeps clear at the foot of the desktop.
const panelDockExtent = _icon + _pad * 2 + _bottom;

/// What macOS's dock is: the apps kept at hand, the ones running and a
/// separator between groups, on glass at the foot of the desktop. A pointer
/// swells the icons around it and names the one under it.
class PanelDock extends StatefulWidget {
  const PanelDock({
    super.key,
    required this.entries,
    required this.running,
    required this.busy,
    required this.onOpen,
    required this.menuOf,
    required this.anchorKeyOf,
  });

  /// Apps in dock order, null for a separator.
  final List<PanelDesktopApp?> entries;
  final Set<PanelDesktopApp> running;

  /// The apps the server is starting, stopping or removing right now.
  final Set<PanelDesktopApp> busy;
  final ValueChanged<PanelDesktopApp> onOpen;
  final List<PopupMenuItem> Function(PanelDesktopApp app) menuOf;

  /// Marks each icon, for a window to find where it minimizes to.
  final GlobalKey Function(PanelDesktopApp app) anchorKeyOf;

  @override
  State<PanelDock> createState() => _PanelDockState();
}

class _PanelDockState extends State<PanelDock> with TickerProviderStateMixin {
  late final _hover = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 160),
  );
  late final _bounce = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 560),
  );
  double? _pointer;
  PanelDesktopApp? _bouncing;

  @override
  void dispose() {
    _hover.dispose();
    _bounce.dispose();
    super.dispose();
  }

  bool get _still => MediaQuery.disableAnimationsOf(context);

  void _onHover(PointerHoverEvent event) {
    if (_still) {
      return;
    }
    setState(() => _pointer = event.localPosition.dx);
    if (_hover.status != AnimationStatus.forward && _hover.value < 1) {
      _hover.forward();
    }
  }

  void _onExit(PointerExitEvent event) {
    _hover.reverse().whenComplete(() {
      if (mounted && _hover.isDismissed) {
        setState(() => _pointer = null);
      }
    });
  }

  void _open(PanelDesktopApp app) {
    if (!widget.running.contains(app) && !_still) {
      _bouncing = app;
      _bounce.forward(from: 0);
    }
    widget.onOpen(app);
  }

  double _restingIcon(double width) {
    final entries = widget.entries;
    final apps = entries.whereType<PanelDesktopApp>().length;
    if (apps == 0) {
      return _icon;
    }
    final separators = entries.length - apps;
    final room =
        width -
        _sideMargin * 2 -
        _pad * 2 -
        separators * _separator -
        (entries.length - 1) * _gap;
    return (room / apps).clamp(_minIcon, _icon);
  }

  double _swell(double distance, double icon) {
    final t = (1 - distance / (icon * _reach)).clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }

  @override
  Widget build(BuildContext context) {
    final entries = widget.entries;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final icon = _restingIcon(width);
        var restingWidth = _pad * 2;
        for (final entry in entries) {
          restingWidth += entry == null ? _separator : icon;
        }
        restingWidth += math.max(0, entries.length - 1) * _gap;
        final restingCenters = <double>[];
        var x = (width - restingWidth) / 2 + _pad;
        for (final entry in entries) {
          final extent = entry == null ? _separator : icon;
          restingCenters.add(x + extent / 2);
          x += extent + _gap;
        }
        return MouseRegion(
          opaque: false,
          hitTestBehavior: HitTestBehavior.deferToChild,
          onHover: _onHover,
          onExit: _onExit,
          child: AnimatedBuilder(
            animation: Listenable.merge([_hover, _bounce]),
            builder: (context, _) => _buildDock(
              context,
              width: width,
              icon: icon,
              restingCenters: restingCenters,
            ),
          ),
        );
      },
    );
  }

  Widget _buildDock(
    BuildContext context, {
    required double width,
    required double icon,
    required List<double> restingCenters,
  }) {
    final entries = widget.entries;
    final pointer = _pointer;
    final strength = Curves.easeOut.transform(_hover.value);
    final sizes = [
      for (final (index, entry) in entries.indexed)
        entry == null
            ? _separator
            : icon *
                  (1 +
                      (_peak - 1) *
                          strength *
                          (pointer == null
                              ? 0
                              : _swell(
                                  (pointer - restingCenters[index]).abs(),
                                  icon,
                                ))),
    ];
    final total =
        _pad * 2 +
        sizes.fold(0.0, (sum, size) => sum + size) +
        math.max(0, entries.length - 1) * _gap;
    final left = (width - total) / 2;
    final panelHeight = icon + _pad * 2;
    final children = <Widget>[
      Positioned(
        left: left,
        bottom: _bottom,
        width: total,
        height: panelHeight,
        child: _DockPanel(height: panelHeight),
      ),
    ];
    int? named;
    var nearest = double.infinity;
    var x = left + _pad;
    final bounce = _bounce.isAnimating
        ? math.sin(math.pi * 2 * _bounce.value).abs() *
              (1 - _bounce.value) *
              _bounceHeight
        : 0.0;
    final colorScheme = context.colorScheme;
    for (final (index, entry) in entries.indexed) {
      final size = sizes[index];
      if (entry == null) {
        children.add(
          Positioned(
            left: x + size / 2 - 0.5,
            bottom: _bottom + _pad + 4,
            width: 1,
            height: icon - 8,
            child: ColoredBox(
              color: colorScheme.onSurface.withValues(alpha: 0.2),
            ),
          ),
        );
        x += size + _gap;
        continue;
      }
      if (pointer != null && strength > 0.5) {
        final distance = (pointer - restingCenters[index]).abs();
        if (distance < nearest && distance <= icon / 2 + _gap) {
          nearest = distance;
          named = index;
        }
      }
      final lift = entry == _bouncing ? bounce : 0.0;
      children.add(
        Positioned(
          left: x,
          bottom: _bottom + _pad + lift,
          width: size,
          height: size,
          child: ContextMenuRegion(
            key: ValueKey(entry),
            menuBuilder: (_) => widget.menuOf(entry),
            child: _DockIcon(
              anchorKey: widget.anchorKeyOf(entry),
              app: entry,
              busy: widget.busy.contains(entry),
              peak: icon * _peak,
              onPressed: () => _open(entry),
            ),
          ),
        ),
      );
      if (widget.running.contains(entry)) {
        children.add(
          Positioned(
            left: x + size / 2 - _dot / 2,
            bottom: _bottom + 2,
            width: _dot,
            height: _dot,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                shape: const CircleBorder(),
                color: colorScheme.onSurface.withValues(alpha: 0.72),
              ),
            ),
          ),
        );
      }
      x += size + _gap;
    }
    if (named != null) {
      var center = left + _pad;
      for (var index = 0; index < named; index++) {
        center += sizes[index] + _gap;
      }
      center += sizes[named] / 2;
      children.add(
        Positioned(
          left: center - 120,
          width: 240,
          bottom: _bottom + _pad + sizes[named] + _labelGap,
          child: Center(
            child: _DockLabel(
              label: entries[named]!.label(context.appLocalizations),
            ),
          ),
        ),
      );
    }
    return SizedBox(
      width: width,
      height: panelDockExtent + icon * (_peak - 1) + 48,
      child: Stack(clipBehavior: Clip.none, children: children),
    );
  }
}

class _DockPanel extends StatelessWidget {
  const _DockPanel({required this.height});

  final double height;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    const radius = BorderRadius.all(Radius.circular(_corner));
    final dark = colorScheme.brightness == Brightness.dark;
    final Widget surface = LiquidGlassScope.of(context)
        ? LiquidGlass(
            style: LiquidGlassStyle.regular(colorScheme),
            borderRadius: radius,
            shadows: dockShadows(colorScheme),
          )
        : ClipRSuperellipse(
            borderRadius: radius,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
              child: ColoredBox(
                color: (dark ? Colors.black : Colors.white).withValues(
                  alpha: dark ? 0.32 : 0.42,
                ),
              ),
            ),
          );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {},
      excludeFromSemantics: true,
      child: surface,
    );
  }
}

class _DockIcon extends StatelessWidget {
  const _DockIcon({
    required this.anchorKey,
    required this.app,
    required this.busy,
    required this.peak,
    required this.onPressed,
  });

  final GlobalKey anchorKey;
  final PanelDesktopApp app;
  final bool busy;

  /// The size the icon is drawn at, for a swell that only scales it.
  final double peak;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: app.label(context.appLocalizations),
      excludeSemantics: true,
      child: GestureDetector(
        key: anchorKey,
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: FittedBox(
          child: SizedBox.square(
            dimension: peak,
            child: RepaintBoundary(
              child: PanelDesktopAppIcon(app: app, size: peak, busy: busy),
            ),
          ),
        ),
      ),
    );
  }
}

/// The name over the icon under the pointer, as macOS shows it.
class _DockLabel extends StatelessWidget {
  const _DockLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: SurfaceLevel.floatingOf(colorScheme).colorOf(colorScheme),
        shape: AppShape.sm,
        shadows: menuShadows(colorScheme),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyle.footnote
              .of(context)
              .copyWith(color: colorScheme.onSurface),
        ),
      ),
    );
  }
}
